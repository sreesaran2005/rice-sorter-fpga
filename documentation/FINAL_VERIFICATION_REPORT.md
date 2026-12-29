# Final Verification Report — Dual-FPGA Rice Sorting Machine

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Date:** 2026-12-04  
**Tools:** Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`), Google Antigravity AI  
**Evidence Logs:** [phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log), [phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log), [phase3_9_vivado_synthesis.log](../reports/phase3_9_vivado_synthesis.log), [phase3_8_vivado_ooc.log](../reports/phase3_8_vivado_ooc.log), [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)

---

## 1. Executive Verification Summary

* **Phase 3.11 Full Regression Result:** **`14 / 14` Vivado `xsim v2025.1` testbenches PASSED (`0` failures)** after all RTL, wrapper, and documentation organization.
  * Core RTL Suite ([run_all_sims.ps1](../scripts/run_all_sims.ps1)): **`10 / 10` PASS**, `CORE_EXIT_CODE=0`.
  * Hardening & BRAM Equivalence Suite ([sim_exp/](../sim_exp)): **`4 / 4` PASS**, `TB_EXIT=0` for all four testbenches.
* **Vivado `2025.1` Out-of-Context (OOC) Synthesis Result:** **`0` errors, `0` critical warnings** across Front `v2` wrapper, Rear BRAM `v2` core, and Rear BRAM `v2` wrapper on benchmark part `xc7a50tfgg484-1` (`@ 40.000 MHz`).
* **Core RTL Preservation:** All `14` original core RTL modules remain unmodified with original timestamps (`02-12-2026`).
* **Scope Boundary Note:** All Vivado timing results reported below are **Out-of-Context (OOC) synthesis estimates**. Full `opt_design` / `place_design` / `route_design` timing closure and physical lab oscilloscope/hardware tests remain **`PENDING`** until `HW-01`–`HW-12` are finalized.

---

## 2. Final Vivado Simulator (`xsim v2025.1.0`) Results (`14 / 14` PASS)

Executed cleanly in Phase 3.11 and logged verbatim in [phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log):

### 2.1 Core RTL Suite (`10 / 10` PASS — `CORE_EXIT_CODE=0`)

| # | Testbench | Primary Target(s) | Sim Time (`$finish`) | Observed Result String | Status |
|---:|---|---|---:|---|---|
| 1 | `tb_crc16_ccitt` | [crc16_ccitt.v](../rtl/common/crc16_ccitt.v) | `5,076 ns` | `TB_CRC16_CCITT: ALL TESTS PASSED` (single-bit error residual `0xb861`) | **PASS** |
| 2 | `tb_manchester` | [manchester_enc.v](../rtl/common/manchester_enc.v), [manchester_dec.v](../rtl/common/manchester_dec.v) | `23,162.5 ns` | `TB_MANCHESTER: ALL TESTS PASSED` (stuck-low error flagged) | **PASS** |
| 3 | `tb_rs485_link` | [rs485_tx.v](../rtl/common/rs485_tx.v), [rs485_rx.v](../rtl/common/rs485_rx.v) | `85,037.5 ns` | `TB_RS485_LINK: ALL TESTS PASSED` (CRC error injection detected) | **PASS** |
| 4 | `tb_sync_controller` | [sync_controller.v](../rtl/common/sync_controller.v) | `390,600 ns` | `TB_SYNC_CONTROLLER: ALL TESTS PASSED` (`56 µs` sync, `64 µs` watchdog, `STOP`) | **PASS** |
| 5 | `tb_pixel_binner_63ch` | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v) | `25,738.5 ns` | `TB_PIXEL_BINNER_63CH: ALL TESTS PASSED` (`4096` px $\rightarrow$ `63` ch) | **PASS** |
| 6 | `tb_data_buffer_63b` | [data_buffer_63b.v](../rtl/rear/data_buffer_63b.v) | `426 ns` | `TB_DATA_BUFFER_63B: ALL TESTS PASSED` (`OR`/`AND`/`FRONT`/`REAR`/fallback) | **PASS** |
| 7 | `tb_ejector_control` | [ejector_control.v](../rtl/rear/ejector_control.v) | `160,800 ns` | `TB_EJECTOR_CONTROL: ALL TESTS PASSED` (delay, `7 ms` ON, `5.04 ms` OFF, E-stop) | **PASS** |
| 8 | `tb_front_camera_master` | [front_camera_master.v](../rtl/front/front_camera_master.v) | `4,075 ns` | `TB_FRONT_CAMERA_MASTER: ALL TESTS PASSED` (ACK/NACK, `8`-err `link_fault`) | **PASS** |
| 9 | `tb_rear_camera_slave` | [rear_camera_slave.v](../rtl/rear/rear_camera_slave.v) | `2,275 ns` | `TB_REAR_CAMERA_SLAVE: ALL TESTS PASSED` (CRC error NACK generation) | **PASS** |
| 10 | `tb_rice_sorter_top` | [rice_sorter_top.v](../rtl/top/rice_sorter_top.v) | `350,866.567 ns` | `TB_RICE_SORTER_TOP: ALL SYSTEM TESTS PASSED` (CRC corruption fallback + `STOP`-drain) | **PASS** |

### 2.2 Phase 3.10 Hardening & BRAM Equivalence Suite (`4 / 4` PASS)

| # | Testbench | Primary Target(s) | Sim Time (`$finish`) | Observed Key Proof Metrics | Status (`TB_EXIT`) |
|---:|---|---|---:|---|---|
| 11 | [tb_spi_and_safety_audit.v](../sim_exp/tb_spi_and_safety_audit.v) | [spi_reg_slave_v2.v](../rtl/experimental_p310/spi_reg_slave_v2.v), [ext_input_sync.v](../rtl/experimental_p310/ext_input_sync.v) | `183,612.5 ns` | `2 MHz` SCK write/read `0155` (`min_miso_setup=187 ns`); `4 MHz` read `00a5` (`min_miso_setup=63 ns`); `10 ns` `CS_N` hold test: legacy `=00a5` (dropped bug) vs. `v2=01fe` (FIXED exact) | **PASS (`0`)** |
| 12 | [tb_ejector_bram_equiv.v](../sim_exp/tb_ejector_bram_equiv.v) | [ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v) vs. Golden [ejector_control.v](../rtl/rear/ejector_control.v) | `1,339,250 ns` | Defined Golden Equivalence Sweep: `errs=0` over `28,628` clks; Post-Reset Stale Audit: `orig_stale=6` (leaked pre-reset ring entries) vs. `v2_stale=0` (suppressed!), `first_post_rst_ch2_fired=1`; total `53,570` clks | **PASS (`0`)** |
| 13 | [tb_wrapper_and_spi.v](../sim_exp/tb_wrapper_and_spi.v) | [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v), [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v) | `298,210 ns` | Full SPI config write/readback, status/telemetry (`merged_defect_snap`), `hw_drv_en`, E-stop & `STOP`-drain (`TB_EXIT=0`) | **PASS (`0`)** |
| 14 | [tb_dual_fpga_bram_wrapper.v](../sim_exp/tb_dual_fpga_bram_wrapper.v) | Dual-FPGA [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v) + [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v) | `533,415 ns` | `rx_ok=5`, `rx_err=1` (injected bit error rejected safely), end-to-end dual-camera `SYNC_DIFF`/`DATA_DIFF` + ejector actuation | **PASS (`0`)** |

---

## 3. Xilinx Vivado `2025.1` OOC Synthesis Verification

Synthesized Out-of-Context on benchmark **`xc7a50tfgg484-1`** (`Speed -1`, `clk_40m = 40.000 MHz` / `25.000 ns` period):

### 3.1 Utilization & Resource Comparison

| Module Build | Source Phase | Slice LUTs (`32,600`) | Slice FFs (`65,200`) | F7 / F8 Muxes | BRAM (`RAMB36E1`) | `ASYNC_REG` Cells |
|---|---|---:|---:|---:|---:|---:|
| `front_board_wrapper` | Phase 3.8 | `880` (`2.70%`) | `846` (`1.30%`) | `—` | `0` | `—` |
| `front_board_wrapper_v2` | **Phase 3.10** | **`937`** (`2.87%`) | **`904`** (`1.39%`) | `2` / `0` | **`0`** | **`13`** |
| `rear_node_top` (Golden FF) | Phase 3.9 | `12,748` (`39.10%`) | `34,589` (`53.05%`) | `4,088` / `1,628` | `0` | `—` |
| `rear_board_wrapper` (Golden FF) | Phase 3.8 | `12,571` (`38.56%`) | `34,763` (`53.32%`) | `4,262` / `1,960` | `0` | `—` |
| `rear_node_top_bram_exp` | Phase 3.9 | `2,678` (`8.21%`) | `1,891` (`2.90%`) | `0` / `0` | `1` (`1.33%`) | `—` |
| `rear_node_top_bram_v2` | **Phase 3.10** | **`2,814`** (`8.63%`) | **`1,902`** (`2.92%`) | `0` / `0` | **`1`** (`1.33%`) | `0` |
| `rear_board_wrapper_bram_exp` | Phase 3.8 | `2,764` (`8.48%`) | `1,989` (`3.05%`) | `—` | `1` (`1.33%`) | `—` |
| `rear_board_wrapper_bram_v2` | **Phase 3.10** | **`2,918`** (`8.95%`) | **`2,020`** (`3.10%`) | `15` / `0` | **`1`** (`1.33%`) | **`9`** |

* **BRAM Reduction Impact (`rear_node_top` vs. `rear_node_top_bram_v2`):** Registers drop by **`32,687` FFs (`-94.50%`)**, LUTs drop by **`9,934` (`-77.93%`)**, and all `4,088` F7 + `1,628` F8 muxes are eliminated in favor of **`1 × RAMB36E1`** (`RAM_MODE=SDP`, `READ_WIDTH_A=72`, `WRITE_WIDTH_B=72`, `WRITE_MODE_A/B=READ_FIRST`, `DOA_REG=0`, `DOB_REG=0`).

### 3.2 OOC Synthesis Timing & DRC Summary (`phase3_10_vivado_synthesis.log`)

| Build Target | Clocks | WNS (`25 ns`) | WHS | WPWS | Failing Endpoints | Critical Path Delay & Levels | Errors / Crit Warnings |
|---|---:|---:|---:|---:|---:|---|---|
| `front_board_wrapper_v2` | `1` (`clk_40m`) | **`+18.879 ns`** | `+0.014 ns` | `+12.000 ns` | `0 / 1,685` | `5.766 ns` (`5` levels: `LUT4=1 LUT6=4`, pixel binner) | `0 / 0` |
| `rear_node_top_bram_v2` | `1` (`clk_40m`) | **`+19.184 ns`** | `+0.258 ns` | `+12.000 ns` | `0 / 3,682` | `5.761 ns` (`5` levels: `LUT6=5`, pixel binner) | `0 / 0` |
| `rear_board_wrapper_bram_v2` | `1` (`clk_40m`) | **`+18.944 ns`** | `+0.014 ns` | `+12.000 ns` | `0 / 3,883` | `5.701 ns` (`5` levels: `LUT4=1 LUT6=4`, pixel binner) | `0 / 0` |

* `RAMB36E1` minimum clock period reported by Vivado `2025.1`: `2.944 ns` (`+22.056 ns` slack at `40 MHz`).

### 3.3 Candidate Xilinx 7-Series Device Capacity (`phase3_7_vivado_feasibility.log`)

| Xilinx Part (`Vivado 2025.1`) | User IOBs | Slice LUTs | Slice FFs | `36Kb` BRAMs | MMCMs | Golden FF Rear Fit (`34,589` FF) | Hardened BRAM `v2` Fit (`2,020` FF, `112` pins) |
|---|---:|---:|---:|---:|---:|:---:|:---:|
| `xc7s25csga324-1` | `150` | `14,600` | `29,200` | `45` | `3` | **FAIL** (`118.5%` FF) | Fits (`6.9%` FF, `112/150` IOB) |
| `xc7s50csga324-1` | `210` | `32,600` | `65,200` | `75` | `5` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/210` IOB) |
| `xc7s50fgga484-1` | `250` | `32,600` | `65,200` | `75` | `5` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/250` IOB) |
| `xc7a35tfgg484-1` | `250` | `20,800` | `41,600` | `50` | `5` | Fits (`83.1%` FF) | Fits (`4.9%` FF, `112/250` IOB) |
| `xc7a50tfgg484-1` *(benchmark)* | `250` | `32,600` | `65,200` | `75` | `5` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/250` IOB) |
| `xc7a100tfgg484-1` | `285` | `63,400` | `126,800` | `135` | `6` | Fits (`27.3%` FF) | Fits (`1.6%` FF, `112/285` IOB) |

---

## 4. Known Limitations & Open Verification Boundaries

1. **OOC Synthesis vs. Final Place-and-Route:** Synthesis timing (`WNS >= +18.879 ns`) does not yet include physical pin placement, package flight times, I/O delay budgets (`HW-04`–`HW-07`), or full routed net delays. Final `opt_design` / `place_design` / `route_design` runs are required once a target board (`HW-01`) and finalized `.xdc` constraints exist.
2. **SPI Speed Constraint:** In single-clock `40 MHz` oversampling, `spi_reg_slave_v2` achieved `187 ns` MISO setup margin at `2.0 MHz` SCK and `63 ns` at `4.0 MHz` SCK; provisional maximum SPI speed is bounded to **`<= 2.0 MHz`** pending final board timing margin.
3. **Behavioral Camera & RS-485 Models in Simulation:** Testbenches verify protocol and logic timing using `4-tap × 8-bit @ 40 MHz` stimulus and modeled `5 m` cable/error injection. Physical Camera Link / LVDS deserialization, transceiver propagation (`t_DZ`, `t_PLH`/`t_PHL`), and inductive pneumatic valve kickback require bench verification on hardware.
4. **Power-On vs. Soft-Reset BRAM Behavior Note:** Initial BRAM contents power up to `0`, and `ejector_control_bram_v2` suppresses stale post-reset ring entries whenever `flight_delay_lines != 0` via `valid_fill_cnt`. When `flight_delay_lines == 0`, the bypass mux outputs incoming decisions directly without reading BRAM.
