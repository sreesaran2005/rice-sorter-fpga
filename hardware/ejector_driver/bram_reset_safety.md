# BRAM Reset & Stale-Memory Safety Report (Phase 3.10)

**Golden Reference (Untouched):** [`ejector_control.v`](../../rtl/rear/ejector_control.v)  
**Phase 3.9 Prototype:** [`ejector_control_bram_exp.v`](../../rtl/experimental/ejector_control_bram_exp.v)  
**Phase 3.10 Hardened Module:** [`ejector_control_bram_v2.v`](../../rtl/experimental_p310/ejector_control_bram_v2.v) (`rear_node_top_bram_v2.v`, `rear_board_wrapper_bram_v2.v`)  
**Verification Evidence:** [phase3_10_simulation.log](../../reports/phase3_10_simulation.log), [phase3_10_vivado_synthesis.log](../../reports/phase3_10_vivado_synthesis.log)  
**Date:** 2026-12-03

---

## 1. Original RTL Reset Behavior & Phase 3.9 Gaps (Task 4)

Inspection of untouched `rtl/rear/ejector_control.v` established two behaviors:
1. **Bit-0 Initial State:** `initial begin for (k=0; k<512; k=k+1) delay_mem[k]=0; end` sets all `512 × 63` bits to zero at FPGA power-on/bitstream configuration.
2. **Mid-Run Reset Vulnerability (`rst_n = 0` after non-zero traffic):** Neither `ejector_control.v` nor `ejector_control_bram_exp.v` clears `delay_mem` on `rst_n = 0`. When `rst_n` returns to `1` (`wr_ptr = 0`) with `flight_delay_lines = D > 0`, the first `D` valid lines read pre-reset rows `[512 - D .. 511]`, firing unintended stale defects (`orig_stale = 6` in `tb_ejector_bram_equiv`).
3. **Un-gated BRAM `WE`:** In Phase 3.9 `ejector_control_bram_exp.v`, `always @(posedge clk) if (decision_valid)` allowed a write even if `rst_n = 0` coincided with `decision_valid = 1`.

---

## 2. Evaluated Reset-Invalidation Trade-Offs

| Approach | Resource Cost | Reset Recovery Latency | Infers `RAMB36E1`? | Verdict |
|---|---|---|---|---|
| **A. Async/sync reset loop clearing all `512` rows** | Reverts to **`32,256 FDCE` + `5.7k` muxes** | `1` clk | **NO (Destroys BRAM)** | Rejected |
| **B. Multi-cycle BRAM scrub FSM (`512` writes)** | `~40` LUTs + `10` FFs | **`512` clks (`12.8 µs`)** blind window after reset | Yes | Slower reset recovery (`12.8 µs`) |
| **C. `512`-bit FF valid bitmap (`valid_map[511:0]`)** | `512` FFs + `512:1` mux | `1` clk | Yes | Unnecessary `512`-FF overhead |
| **D. `10`-bit `valid_fill_cnt[9:0]` Ring Occupancy Tracker (`CHOSEN`)** | **`10`-bit counter + `1`-bit `slot_is_valid` (`+11` FFs!)** | **`0` clks (Instant reset!)** | **YES (`1 × RAMB36E1` Verified)** | **Optimal: Zero reset downtime & instant suppression** |

---

## 3. Hardened Implementation (`ejector_control_bram_v2.v`)

1. **Reset-Gated BRAM Write Enable:**
   ```verilog
   always @(posedge clk) begin
       if (rst_n && decision_valid) begin
           delay_mem[wr_ptr] <= decision_63b;
           ram_dout          <= delay_mem[rd_ptr];
       end
   end
   ```
   Vivado `2025.1` confirms `RAMB36E1` (`SDP`, `512 × 72`, `DOA_REG = 0`) inference is **100% retained**.
2. **Occupancy-Tracked Stale Suppression (`valid_fill_cnt[9:0]`):**
   * On `rst_n = 0`: `wr_ptr <= 0`, `valid_fill_cnt <= 0`, `slot_is_valid <= 0`.
   * On each post-reset `decision_valid = 1`: `valid_fill_cnt` increments saturating at `512`. `slot_is_valid` asserts iff `(flight_delay_lines == 0) || (valid_fill_cnt >= {1'b0, flight_delay_lines})`.
   * Output multiplexer: `delayed_vec = !slot_is_valid ? 63'd0 : (bypass_sel ? bypass_data : ram_dout)`.
   * **Intentionally Documented Behavioral Improvement Over Legacy Golden RTL:** For the first `D` lines (`0 .. D-1`) immediately following a mid-run `rst_n`, `ejector_control_bram_v2.v` masks stale pre-reset slots to `63'd0`, whereas legacy `ejector_control.v` leaks stale pre-reset vectors (`6` false fires observed in `tb_ejector_bram_equiv`). From line `D` onward (and on first power-up), `ejector_control_bram_v2.v` matches golden `ejector_control.v` **100% bit-for-bit**, including immediate handling of the very first post-reset defect (`Line 0` firing cleanly at `Line D`).

---

## 4. Verification Summary (`xsim` & Vivado `2025.1`)

| Check | Evidence & Measured Observation | Status |
|---|---|---|
| **1–2. Stale Suppression & Write Disable** (`tb_ejector_bram_equiv`) | Synchronous `rst_n=0` + `decision_valid=1` + full `512`-row dirty prefill (`Ch7=1`): golden leaked **`orig_stale=6`**, `v2` produced **`v2_stale=0`** | **PASS** |
| **3. First Valid Post-Reset Defect** (`tb_ejector_bram_equiv`) | Post-reset Line `0` (`Ch2`) withheld cleanly across lines `0..3` and fired **accurately at Line `4`** (`delay=4`, `first_post_rst_ch2_fired=1`) | **PASS** |
| **4–7. Equivalence Sweep (`0..511`, `63` ch, `STOP`, `force_all_off`)** | **`28,628` clks** defined equivalence + rollover (`511->0`) + `53,570` total simulation clks (`0` unintended pulses) | **PASS** |
| **Vivado `2025.1` BRAM & Timing** (`phase3_10_vivado_synthesis.log`) | `rear_node_top_bram_v2`: `2,814` LUTs (`8.63%`), `1,902` FFs (`+11` FFs vs P3.9), **`1 × RAMB36E1`**, **`WNS = +19.184 ns`** | **PASS (`OOC`)** |
