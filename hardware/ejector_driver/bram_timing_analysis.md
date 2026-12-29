# Rear FPGA BRAM Timing Analysis Report (Phase 3.9)

**Synthesis Tool:** Xilinx Vivado `v2025.1` (`Build 6140274`, `xc7a50tfgg484-1`, Speed `-1`, OOC Mode)  
**Constraint Scope:** `create_clock -period 25.000 clk_40m` (`40.000 MHz`) — provisional XDCs ([rear_fpga_provisional.xdc](../../constraints/rear_fpga_provisional.xdc), [rear_board_wrapper_provisional.xdc](../../constraints/rear_board_wrapper_provisional.xdc))  
**Source Log:** [phase3_9_vivado_synthesis.log](../../reports/phase3_9_vivado_synthesis.log)  
**Date:** 2026-12-03

> **Important Scope Notice:** All timing numbers reported below are **post-synthesis Out-of-Context (`OOC`) wireload estimates** (using `UNPLACED` routing delays). They do **NOT** constitute final hardware timing closure, which requires full Place-and-Route (`opt_design` / `place_design` / `route_design`) once `HW-01`..`HW-12` (package, pins, and camera `set_input_delay` / `set_output_delay`) are confirmed.

---

## 1. Vivado 2025.1 Timing Summary Comparison (`40.000 MHz` Clock)

| Metric | **A. Original FF** (`rear_node_top`) | **B. Experimental BRAM** (`rear_node_top_bram_exp`) | **C. Experimental BRAM Wrapper** (`rear_board_wrapper_bram_exp`) |
|---|---|---|---|
| **Worst Negative Slack (`WNS`)** | `+17.528 ns` | **`+19.184 ns`** (`+1.656 ns` better) | **`+18.944 ns`** |
| **Total Negative Slack (`TNS`)** | `0.000 ns` (`0` / `68,974` endpoints) | `0.000 ns` (`0` / `3,667` endpoints) | `0.000 ns` (`0` / `3,849` endpoints) |
| **Worst Hold Slack (`WHS`)** | `+0.258 ns` | `+0.258 ns` | `+0.108 ns` *(with `0.150 ns` hold uncertainty)* |
| **Worst Pulse Width Slack (`WPWS`)** | `+12.000 ns` | `+12.000 ns` | `+12.000 ns` (`RAMB36E1` min period `2.944 ns`, slack `+22.056 ns`) |
| **Worst Setup Data Path Delay** | `7.417 ns` (`9` logic levels) | **`5.761 ns`** (`5` logic levels) | **`5.701 ns`** (`5` logic levels) |
| **Top Critical Path (`From -> To`)** | `u_ejector_ctrl/wr_ptr_reg[0]_rep__1/C` $\rightarrow$ `delayed_vec_reg[24]/D` | `gen_binner.u_binner/ch_idx_reg[2]/C` $\rightarrow$ `accum_63b_reg[23]/D` | `u_rear_core/gen_binner.u_binner/pix_in_ch_reg[4]/C` $\rightarrow$ `accum_63b_reg[0]/D` |

---

## 2. Critical Path & BRAM Access Timing Mechanics

```mermaid
flowchart LR
    FF_PATH["Design A (Original FF):<br/>wr_ptr_reg -> rd_ptr subtractors -> 512:1 LUT6/F7/F8 Mux Tree -> delayed_vec_reg<br/>7.417 ns (9 levels, WNS = +17.528 ns)"]
    BRAM_PATH["Designs B & C (RAMB36E1):<br/>u_ejector_ctrl/delay_mem_reg clocked @ 40 MHz (Min Period 2.944 ns)<br/>Delay path drops OFF top critical list! Max path shifts to pixel_binner_63ch (5.701 ns, WNS = +18.944 ns)"]
```

1. **Zero Extra Pipeline Latency Confirmed (`DOA_REG = 0`, `DOB_REG = 0`):**
   * `RAMB36E1` reads synchronously on `posedge clk_40m` (`CLKARDCLK`), latching the `63`-bit output word into its internal sense-amp latch (`DOA_REG = 0`) in **`1` clock cycle** — identical to `delayed_vec <= delay_mem[rd_ptr]` in `ejector_control.v`.
   * Because `delayed_vec = bypass_sel ? bypass_data : ram_dout` only adds a single `2:1` mux (`LUT3`) feeding `ch_state[i]` FFs (evaluated strictly when `delayed_valid == 1`), `RAMB36E1` access fits easily inside `25.000 ns` with `> 18 ns` margin.
2. **Hold Time & Clock Domain Margins:**
   * Fastest intra-clock hold path on `C` sits inside `rs485_rx/rx_shift_reg[12] -> [13]` (`+0.108 ns` slack even with `0.150 ns` XDC hold uncertainty).
   * `RAMB36E1` minimum clock period (`CLKARDCLK` / `CLKBWRCLK`) is `2.944 ns` (`339.7 MHz`), giving `+22.056 ns` pulse-width/period margin at `40.000 MHz`.

---

## 3. Timing Items Deferred to Full Place & Route (`HW-01..07`)

* **Unconstrained I/O Ports (`C_EXP_REAR_WRAPPER_BRAM` `check_timing`):** `33` camera input ports (`pix_data_4tap[31:0]`, `pix_valid`) and `1` camera output (`cam_line_trig`) remain unconstrained awaiting camera datasheet timings (`HW-04..HW-07`).
* **Placed Routing Delay:** Final routed interconnect delay (`place_design`/`route_design`) can only be signed off once `HW-01` (exact FPGA part & package) and `.xdc` `PACKAGE_PIN` locations are confirmed.
