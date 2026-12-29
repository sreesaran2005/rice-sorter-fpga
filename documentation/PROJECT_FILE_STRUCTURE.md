# Project File Structure & Inventory (`rice_sorter_fpga`)

**Date:** 2026-12-04  
**Tools Used:** Google Antigravity AI + Xilinx Vivado `2025.1` + Vivado Simulator (`xsim v2025.1.0`)

---

## 1. Directory Tree Overview

```text
rice_sorter_fpga/
├── README.md                              # Root project guide & Vivado workflow
├── constraints/                           # Provisional XDC templates (NO fixed pins)
├── documentation/                         # Phase reports, specs, & final submission docs
├── hardware/                              # Hardware architecture, RS-485, driver & SPI studies
│   ├── communication/                     # 5 m dual-pair 10 Mbps RS-485 engineering docs
│   ├── ejector_driver/                    # 63-ch driver, BRAM study & SPI safety audits
│   ├── front_fpga/                        # Front FPGA hardware & board integration docs
│   ├── power_supply/                      # Rear 7-domain power & grounding architecture
│   └── rear_fpga/                         # Rear FPGA hardware & board integration docs
├── reports/                               # Raw Xilinx Vivado xsim & synthesis logs
├── rtl/                                   # Verilog HDL sources (core vs. wrappers separated)
│   ├── common/                            # Shared untouched core RTL (7 modules)
│   ├── front/                             # Front FPGA untouched core RTL (2 modules)
│   ├── rear/                              # Rear FPGA untouched core RTL (4 modules)
│   ├── top/                               # Dual-FPGA simulation-only harness (1 module)
│   ├── wrappers/                          # Phase 3.8 provisional board wrappers (3 modules)
│   ├── experimental/                      # Phase 3.8/3.9 BRAM study RTL (3 modules)
│   └── experimental_p310/                 # Phase 3.10 hardened BRAM/SPI/sync RTL (6 modules)
├── scripts/                               # Vivado TCL project & PowerShell sim scripts
├── sim/                                   # Original 10 core RTL testbenches
└── sim_exp/                               # Extended BRAM equiv, SPI, wrapper & dual-FPGA TBs (4)
```

---

## 2. Core Untouched RTL Files (`14` Modules — Zero Edits Since Creation)

| Directory | File | Module Role |
|---|---|---|
| `rtl/common/` | [crc16_ccitt.v](../rtl/common/crc16_ccitt.v) | Combinational next-CRC-16-CCITT (`0x1021`, init `0xFFFF`, `0x0000` residual check) |
| `rtl/common/` | [manchester_enc.v](../rtl/common/manchester_enc.v) | `10.000 Mbps` IEEE 802.3 Manchester encoder (`HALF_BIT_CLKS=2` @ `40 MHz`) |
| `rtl/common/` | [manchester_dec.v](../rtl/common/manchester_dec.v) | `4×` oversampled Manchester decoder with `0xFE` SFD lock & `[3..5]` edge tracker |
| `rtl/common/` | [rs485_tx.v](../rtl/common/rs485_tx.v) | Packet framer (`0xFE` + `Ctrl` + `LineID` + `64b` + `Exp` + `CRC16`) + `100 ns` `DE` guards |
| `rtl/common/` | [rs485_rx.v](../rtl/common/rs485_rx.v) | Dynamic packet deframer (`20 µs` frame timeout, `CRC16` check, `rs485_re_n`) |
| `rtl/common/` | [sync_controller.v](../rtl/common/sync_controller.v) | Master/Slave `56 µs` line sync (`STOP`/`ARM`/`LINE_SYNC`), `64 µs` watchdog |
| `rtl/common/` | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v) | `4,096`-pixel `4-tap` divider-free defect binner (`Ch0..61`: `65 px`; `Ch62`: `66 px`) |
| `rtl/front/` | [front_camera_master.v](../rtl/front/front_camera_master.v) | Master line FSM (`37.5 µs` camera / `10 µs` ACK timeouts, `MAX_CONSEC_ERR=8` link fault) |
| `rtl/front/` | [front_node_top.v](../rtl/front/front_node_top.v) | **Front FPGA Core Top** (`216` raw port bits) |
| `rtl/rear/` | [rear_camera_slave.v](../rtl/rear/rear_camera_slave.v) | Slave line FSM (`250 ns` turnaround, `LINE_ID` match, ACK `4'hA` / NACK `4'h5`) |
| `rtl/rear/` | [data_buffer_63b.v](../rtl/rear/data_buffer_63b.v) | Double-buffered `OR`/`AND`/`FRONT`/`REAR` merger + missing-Front fallback |
| `rtl/rear/` | [ejector_control.v](../rtl/rear/ejector_control.v) | **Golden** `512 × 63` delay ring + `63` valve FSMs (`7 ms` ON, `5.04 ms` OFF) + `STOP`-drain |
| `rtl/rear/` | [rear_node_top.v](../rtl/rear/rear_node_top.v) | **Rear FPGA Core Top** (`372` raw port bits) |
| `rtl/top/` | [rice_sorter_top.v](../rtl/top/rice_sorter_top.v) | **Simulation-Only Dual-FPGA Harness** (`557` ports + RS-485 bus & fault injection) |

---

## 3. Board Wrappers & Hardened Experimental RTL (`rtl/wrappers/`, `rtl/experimental*`)

* **`rtl/wrappers/` (Phase 3.8 Wrappers Over Untouched Cores):**
  * [spi_reg_slave.v](../rtl/wrappers/spi_reg_slave.v) *(superseded by `_v2` after Phase 3.9 `10 ns` `CS_N` hold audit)*
  * [front_board_wrapper.v](../rtl/wrappers/front_board_wrapper.v) (`50` physical pins)
  * [rear_board_wrapper.v](../rtl/wrappers/rear_board_wrapper.v) (`112` physical pins)
* **`rtl/experimental/` (Phase 3.8–3.9 Initial BRAM Study):**
  * [ejector_control_bram_exp.v](../rtl/experimental/ejector_control_bram_exp.v), [rear_node_top_bram_exp.v](../rtl/experimental/rear_node_top_bram_exp.v), [rear_board_wrapper_bram_exp.v](../rtl/experimental/rear_board_wrapper_bram_exp.v)
* **`rtl/experimental_p310/` (Phase 3.10 Approved Controlled-Integration Baseline):**
  * [spi_reg_slave_v2.v](../rtl/experimental_p310/spi_reg_slave_v2.v) — fixes `CS_N`/`SCK` skew & overflow lock (`≤ 2 MHz` provisional)
  * [ext_input_sync.v](../rtl/experimental_p310/ext_input_sync.v) — `ASYNC_REG` `2-FF` synchronizer + asymmetric switch debounce
  * [ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v) — `1 × RAMB36E1` + `rst_n` gated `WE` + `10`-bit `valid_fill_cnt` stale suppression
  * [rear_node_top_bram_v2.v](../rtl/experimental_p310/rear_node_top_bram_v2.v), [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v), [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)

---

## 4. Testbenches, Scripts & Provisional Constraints

* **`sim/` (`10` Core Testbenches):** `tb_crc16_ccitt.v`, `tb_manchester.v`, `tb_rs485_link.v`, `tb_sync_controller.v`, `tb_pixel_binner_63ch.v`, `tb_data_buffer_63b.v`, `tb_ejector_control.v`, `tb_front_camera_master.v`, `tb_rear_camera_slave.v`, `tb_rice_sorter_top.v`.
* **`sim_exp/` (`4` Phase 3.8–3.10 Hardening Testbenches):** [tb_ejector_bram_equiv.v](../sim_exp/tb_ejector_bram_equiv.v), [tb_spi_and_safety_audit.v](../sim_exp/tb_spi_and_safety_audit.v), [tb_wrapper_and_spi.v](../sim_exp/tb_wrapper_and_spi.v), [tb_dual_fpga_bram_wrapper.v](../sim_exp/tb_dual_fpga_bram_wrapper.v).
* **`scripts/`:** [run_all_sims.ps1](../scripts/run_all_sims.ps1), [create_front_project.tcl](../scripts/create_front_project.tcl), [create_rear_project.tcl](../scripts/create_rear_project.tcl), [create_project.tcl](../scripts/create_project.tcl) (simulation top).
* **`constraints/` (Provisional — All `PACKAGE_PIN` Commented):** `front_fpga_provisional.xdc`, `rear_fpga_provisional.xdc`, `rice_sorter_provisional.xdc`, `front_board_wrapper_provisional.xdc`, `rear_board_wrapper_provisional.xdc`.
* **`reports/` (Vivado Logs):** `phase3_2_sim_run.log`, `phase3_5_rs485_sim.log`, `phase3_6_ejector_sim.log`, `phase3_7_vivado_feasibility.log`, `phase3_8_core_sims.log`, `phase3_8_vivado_ooc.log`, `phase3_8_xsim_exp.log`, `phase3_9_simulation.log`, `phase3_9_vivado_synthesis.log`, `phase3_10_simulation.log`, `phase3_10_vivado_synthesis.log`, and `phase3_11_final_simulation.log`.
