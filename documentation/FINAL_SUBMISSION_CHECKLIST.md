# Final Academic Submission Checklist (`rice_sorter_fpga`)

**Date:** 2026-12-04  
**Tools:** Google Antigravity AI, Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`)  
**Submission Readiness Verdict:** **READY FOR ACADEMIC SUBMISSION** *(with `HW-01`–`HW-12` physical PCB specs cleanly labeled `PENDING`)*

---

## 1. Core RTL Preservation Audit (`14 / 14` Untouched Modules)

| Category | Module File | Untouched (`02-12-2026`) | Verified in `xsim` |
|---|---|---:|---:|
| Common (`7`) | `rtl/common/crc16_ccitt.v` | Verified | PASS |
| Common | `rtl/common/manchester_enc.v` | Verified | PASS |
| Common | `rtl/common/manchester_dec.v` | Verified | PASS |
| Common | `rtl/common/rs485_tx.v` | Verified | PASS |
| Common | `rtl/common/rs485_rx.v` | Verified | PASS |
| Common | `rtl/common/sync_controller.v` | Verified | PASS |
| Common | `rtl/common/pixel_binner_63ch.v` | Verified | PASS |
| Front (`2`) | `rtl/front/front_camera_master.v` | Verified | PASS |
| Front | `rtl/front/front_node_top.v` | Verified | PASS |
| Rear (`4`) | `rtl/rear/rear_camera_slave.v` | Verified | PASS |
| Rear | `rtl/rear/data_buffer_63b.v` | Verified | PASS |
| Rear | `rtl/rear/ejector_control.v` | Verified | PASS |
| Rear | `rtl/rear/rear_node_top.v` | Verified | PASS |
| Top (`1`) | `rtl/top/rice_sorter_top.v` | Verified | PASS |

---

## 2. Wrappers & Hardened Experimental RTL (`rtl/wrappers/`, `rtl/experimental/`, `rtl/experimental_p310/`)

* [x] `rtl/wrappers/` (`3` modules): Phase 3.8 baseline SPI wrappers kept separate from core RTL.
* [x] `rtl/experimental/` (`3` modules): Phase 3.8/3.9 initial `RAMB36E1` study kept separate for traceability.
* [x] `rtl/experimental_p310/` (`6` modules): Approved controlled-integration baseline (`spi_reg_slave_v2.v`, `ext_input_sync.v`, `ejector_control_bram_v2.v`, `rear_node_top_bram_v2.v`, `front_board_wrapper_v2.v`, `rear_board_wrapper_bram_v2.v`).

---

## 3. Simulation & Synthesis Evidence (`14 / 14` TBs + OOC Synthesis)

* [x] `sim/` (`10` Core Testbenches) executed via `scripts/run_all_sims.ps1` $\rightarrow$ **`10 / 10` PASS**, `CORE_EXIT_CODE=0`.
* [x] `sim_exp/` (`4` Hardening & Equivalence Testbenches: `tb_spi_and_safety_audit.v`, `tb_ejector_bram_equiv.v`, `tb_wrapper_and_spi.v`, `tb_dual_fpga_bram_wrapper.v`) $\rightarrow$ **`4 / 4` PASS**, `TB_EXIT=0` each.
* [x] Phase 3.11 combined regression log saved at [phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log).
* [x] Vivado `2025.1` OOC synthesis logs archived ([phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log), `0` errors, `0` critical warnings; `WNS >= +18.879 ns` at `40 MHz`).
* [x] Xilinx 7-series capacity survey archived ([phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)).

---

## 4. Build Scripts & Provisional XDC Constraints

* [x] [run_all_sims.ps1](../scripts/run_all_sims.ps1) verified (`ALL 10 VIVADO TESTBENCHES COMPLETED.`).
* [x] [create_front_project.tcl](../scripts/create_front_project.tcl) (`top = front_node_top`, rejects `"PENDING"`, zero testbench leakage into synth).
* [x] [create_rear_project.tcl](../scripts/create_rear_project.tcl) (`top = rear_node_top`, rejects `"PENDING"`, zero testbench leakage into synth).
* [x] [create_project.tcl](../scripts/create_project.tcl) (simulation-top dual-FPGA project creation).
* [x] Provisional XDC files (`constraints/*.xdc`) contain `40.000 MHz` timing definitions with zero fabricated `PACKAGE_PIN` assignments.

---

## 5. Final Submission Documentation Suite

* [x] Root [README.md](../README.md) created with verified scripts & repository guide.
* [x] [FINAL_PROJECT_REPORT.md](FINAL_PROJECT_REPORT.md) (`16` core academic sections + Title Page, Certificate, & Declaration placeholders).
* [x] [FINAL_PROJECT_PRESENTATION.md](FINAL_PROJECT_PRESENTATION.md) (`10`-slide B.E. ECE academic defense deck + speaker notes).
* [x] [FINAL_SYSTEM_ARCHITECTURE.md](FINAL_SYSTEM_ARCHITECTURE.md) complete with editable Mermaid topology.
* [x] [FINAL_VERIFICATION_REPORT.md](FINAL_VERIFICATION_REPORT.md) complete (`14/14` sim + OOC synthesis tables).
* [x] [FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md) complete (`HW-01`–`HW-12` status).
* [x] [PROJECT_FILE_STRUCTURE.md](PROJECT_FILE_STRUCTURE.md) complete.
* [x] [FINAL_SUBMISSION_CHECKLIST.md](FINAL_SUBMISSION_CHECKLIST.md) complete (this file).

---

## 6. Open External Hardware Items (`PENDING` — Outside Academic Simulation Scope)

* **`HW-01`–`HW-03`:** Final FPGA part/package selection, speed/temp grade, and `VCCO` bank assignment (`PENDING`).
* **`HW-04`–`HW-07`:** Final `4096`-pixel camera model, electrical PHY, pixel depth, tap count/`pclk` clock domain, and `EXSYNC` level (`PENDING`).
* **`HW-08`–`HW-12`:** Isolated RS-485 PHY/connector parts, `12/24 VDC` solenoid coil datasheet, worst-case simultaneous valve duty cycle, and main PSU sizing (`PENDING`).
* **Post-PCB Tasks:** Final `.xdc` pin lock, full Vivado `place_design`/`route_design` timing closure, and bench lab tests (`PENDING`).
