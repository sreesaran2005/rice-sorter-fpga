# Rear FPGA Delay Memory Optimization Report (Phase 3.8)

**Target Module Evaluated:** [`ejector_control.v`](../rtl/rear/ejector_control.v) (`512 × 63 = 32,256` bits)  
**Experimental Study Module (Original RTL Untouched):** [`ejector_control_bram_exp.v`](../rtl/experimental/ejector_control_bram_exp.v)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-03  
**Status:** **VIVADO SYNTHESIS & XSIM EQUIVALENCE VERIFIED — ORIGINAL `rtl/rear/ejector_control.v` PRESERVED UNMODIFIED**

---

## 1. Root-Cause Audit: Why `ejector_control.v` Synthesized as 32,256 Flip-Flops Instead of BRAM

Inspection of lines `51–86` of [`ejector_control.v`](../rtl/rear/ejector_control.v) reveals why Vivado `2025.1` bypassed Xilinx Block RAM despite the `512 × 63` storage structure:

1. **Async Reset Around RAM Output Latch:** `delay_mem[rd_ptr]` feeds `delayed_vec` inside an `always @(posedge clk or negedge rst_n)` block containing `if (!rst_n) delayed_vec <= 0`. Xilinx 7-Series `RAMB36E1` / `RAMB18E1` primitives have synchronous reset (`RSTRAM`) or no reset on the array/internal output register, **not** an asynchronous `negedge rst_n` clear integrated across the muxed output path.
2. **Inline Zero-Delay Bypass Mux:** Mixing `if (flight_delay_lines == 0) delayed_vec <= decision_63b; else delayed_vec <= delay_mem[rd_ptr];` inside the same async-reset sequential block prevented BRAM template recognition, forcing Vivado to implement `delay_mem` as **`32,256 FDRE` registers**, **`11,296 LUT6`**, **`4,284 MUXF7`**, and **`2,016 MUXF8`**.

*(This also resolves the provisional assumption in Phase 3.4 [rear_fpga_hardware_architecture.md](rear_fpga/rear_fpga_hardware_architecture.md) line 115, which previously assumed `delay_mem` would infer BRAM.)*

---

## 2. Experimental BRAM Architecture (`ejector_control_bram_exp.v`)

Without touching any of the 14 existing core RTL files, [`ejector_control_bram_exp.v`](../rtl/experimental/ejector_control_bram_exp.v) isolates the `512 × 63` array into a Xilinx-compatible Simple Dual-Port (SDP) synchronous template:

```mermaid
flowchart LR
    DV["decision_valid &<br/>decision_63b[62:0]"] --> RAM["always @(posedge clk)<br/>(* ram_style = 'block' *)<br/>delay_mem[0:511] -> 1 x RAMB36E1<br/>(512x63 SDP, no async rst)"]
    DV --> BYP_REG["Async-Reset Regs:<br/>wr_ptr, bypass_sel (delay==0),<br/>bypass_data, delayed_valid"]
    RAM -->|"ram_dout (1 clk)"| MUX["delayed_vec =<br/>bypass_sel ? bypass_data : ram_dout"]
    BYP_REG --> MUX
    MUX --> FSM["63 x Parallel Valve FSMs<br/>(V_IDLE -> V_OPEN -> V_CLOSE_GUARD)"]
```

### Design Properties Verified
* **BRAM Sizing:** `512` deep × `63` wide = `32,256` bits fits cleanly inside **one `RAMB36E1`** configured by Vivado in `512 × 72` SDP mode (`RAMB36` holds up to `36,864` bits = `512 × 72`), using `0` additional `RAMB18E1` tiles.
* **Latency:** Exact **1 clock cycle** from `decision_valid` asserted to `delayed_vec`/`delayed_valid` ready (matching `ejector_control.v`'s `1`-clock `delayed_vec` pipeline stage identically).
* **Write/Read Safety:** For `flight_delay_lines > 0`, `rd_ptr = wr_ptr - flight_delay_lines != wr_ptr`, so `PORT A` write and `PORT B` read never collide on the same row. When `flight_delay_lines == 0`, `bypass_sel` selects `bypass_data` identically in `1` clock.

---

## 3. Vivado 2025.1 Measured Comparison: Flip-Flop vs. BRAM (`OOC Synthesis`)

All results below were directly synthesized and reported by **Vivado v2025.1** in [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log) and [phase3_8_vivado_ooc.log](../reports/phase3_8_vivado_ooc.log) (`0` errors, `0` critical warnings):

| Metric | Raw Core FF (`rear_node_top`, `xc7a50t`) | Wrapped FF (`rear_board_wrapper`, `xc7a50t`) | Experimental Raw BRAM (`rear_node_top_bram_exp`, `xc7a50t`) | Experimental Wrapped BRAM (`rear_board_wrapper_bram_exp`, `xc7a50t` & `xc7s50`) | Delta (Wrapped FF $\rightarrow$ Wrapped BRAM) |
|---|---|---|---|---|---|
| **Verification Status** | Vivado OOC Synthesized | Vivado OOC Synthesized | Vivado OOC Synthesized | Vivado OOC Synthesized | Measured (`xc7a50t`) |
| **Slice LUTs** | `12,701` (`38.96%`) | `12,571` (`38.56%`) | **`2,678` (`8.21%`)** | **`2,764` (`8.48%`)** | **`-9,807` LUTs (`-78.0%`)** |
| **Slice Registers (FFs)** | `34,605` (`53.08%`) | `34,763` (`53.32%`) | **`1,891` (`2.90%`)** | **`1,989` (`3.05%`)** | **`-32,774` FFs (`-94.3%`)** |
| **F7 / F8 Muxes** | `4,284` / `2,016` | `4,262` / `1,960` | **`0` / `0`** | **`15` / `0`** | **`-4,247` F7 / `-1,960` F8** |
| **Block RAM Tiles (`RAMB36E1`)** | `0` | `0` | **`1` (`1.33%`)** | **`1` (`1.33%`)** | **`+1 × RAMB36E1`** |
| **WNS (`@ 40 MHz` = `25 ns`)** | `n/a` *(no XDC in P3.7)* | `+17.616 ns` (`69,307` endpts) | **`+19.184 ns`** (`3,667` endpts) | **`+18.944 ns`** (`3,849` endpts) | **`+1.328 ns` faster slack** |
| **WHS / WPWS** | `n/a` | `+0.108 ns` / `+12.000 ns` | `+0.258 ns` / `+12.000 ns` | `+0.108 ns` / `+12.000 ns` | Zero hold/PW violations |
| **RAMB36E1 Min Period** | `n/a` | `n/a` | `2.944 ns` (`+22.056 ns` slack) | `2.944 ns` (`+22.056 ns` slack) | Well within `25.0 ns` |

---

## 4. Behavioral Compatibility & `xsim` Equivalence Verification

* **Vivado `xsim v2025.1.0` Test (`tb_ejector_bram_equiv`):** Instantiated untouched `ejector_control` side-by-side with `ejector_control_bram_exp` across `23,691` clock cycles (`592,275 ns`) covering:
  1. Zero-delay bypass (`flight_delay_lines = 0`),
  2. Multi-channel delayed hits + pulse coalescing (`flight_delay_lines = 4`),
  3. Autonomous `STOP`-drain valve closing without `decision_valid`,
  4. Full ring-buffer wraparound at maximum programmable delay (`flight_delay_lines = 511`), and
  5. Emergency `force_all_off` shutoff.
  * **Observed Result:** **`PASS: tb_ejector_bram_equiv matched 100% cycle-for-cycle (fires=8, cyc=23691)`** ([phase3_8_xsim_exp.log](../reports/phase3_8_xsim_exp.log)).
* **Behavioral Caveat on Mid-Run Reset:** Both original `ejector_control.v` and `ejector_control_bram_exp.v` zero-initialize `delay_mem` at bitstream load (`initial` loop) and do **not** scrub all `512` addresses if `rst_n` pulses mid-operation without stopping camera streaming. Since `wr_ptr` writes clean `decision_63b` vectors continuously from `sync_controller` startup and `eject_enable` only allows firing after valid lines propagate through `flight_delay_lines`, behavior is functionally identical to unmodified RTL.

---

## 5. Engineering Recommendation (Unapplied Until Phase 3.9+ Approval)

* **Keep original `rtl/rear/ejector_control.v` untouched** until user approval of Phase 3.8 and `HW-01` confirmation.
* **Recommendation:** Once Phase 3.9 opens, adopting `ejector_control_bram_exp`'s `RAMB36E1` pattern saves **`32,774` FFs (`94.3%`)** and **`9,807` LUTs (`78.0%`)**, eliminates heavy routing congestion from `6,222` muxes, improves `40 MHz` timing slack (`+18.94 ns`), and allows even `XC7A35T` (`~5%` FF) or `XC7S50` (`3.05%` FF) to preserve `> 90%` free logic/BRAM for future color-sorting DSP or Vivado ILA probes.
