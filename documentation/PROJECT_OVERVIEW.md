# Rice Sorting Machine — Dual-FPGA Synchronization & 63-Channel Ejector Control

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Toolchain:** Xilinx Vivado `2025.1` & Vivado Simulator (`xsim v2025.1.0`)

---

## Overview

This repository implements a deterministic **dual-Xilinx FPGA control system** that synchronizes opposing **Front** and **Rear** `4096`-pixel line scan cameras at a **`56.000 µs` scan line period (`40.000 MHz` system clock)** across a `5 m` dual-pair RS-485 link and actuates **`63` parallel pneumatic ejector channels**.

* **Front FPGA ([front_node_top.v](../rtl/front/front_node_top.v) / [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v)):** Line master (`SYNC_DIFF`), `4096`-pixel `4-tap` defect binner (`63` channels), and `10.000 Mbps` IEEE 802.3 Manchester RS-485 transmitter with `CRC-16-CCITT`.
* **Rear FPGA ([rear_node_top.v](../rtl/rear/rear_node_top.v) / [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)):** Sync slave (`64 µs` watchdog), Manchester RX + `ACK`/`NACK` responder, Rear pixel binner, dual-view merger (`OR`/`AND`/`FRONT`/`REAR` + fail-safe), `0..511`-line (`0..28.616 ms`) flight delay memory, and `63` parallel valve timing FSMs (`7.000 ms` ON, `5.040 ms` OFF guard, autonomous `STOP`-drain).

---

## Key Specifications

| Parameter | Specification |
|---|---|
| **System Clock** | `40.000 MHz` (`25.000 ns` period; `2,240` clocks/line) |
| **Line Scan Rate** | `56.000 µs` (`17.857 kHz`), `line_end_pulse` at `55.600 µs` |
| **Camera Resolution** | `4,096` pixels/line (provisional `4-tap × 8-bit` @ `40 MHz` = `25.6 µs`) |
| **Ejector Array** | `63` channels (`Ch0..61`: `65` px; `Ch62`: `66` px), `~4.2 mm` spacing |
| **Inter-Board Link** | `5 m` cable, `2` RS-485 pairs (`SYNC_DIFF` + `10.000 Mbps` Manchester `DATA_DIFF`, `CRC-16-CCITT`) |
| **Flight Delay & Pulses** | `0..511` lines (`0..28.616 ms`); default `7.000 ms` (`125` lines) ON / `5.040 ms` (`90` lines) OFF |
| **Board SPI Interface** | `24`-bit Mode 0 (`SCK <= 2.0 MHz`), reducing raw I/O to `50` pins (Front) / `112` pins (Rear) |

---

## Directory Structure

```text
rice_sorter_fpga/
├── README.md                  # Repository overview & Vivado workflow
├── constraints/               # Provisional XDC templates (NO fixed pins)
├── documentation/             # Final project reports, architecture, & specs
├── hardware/                  # Board architecture, RS-485, ejector & SPI audits
├── reports/                   # Raw Vivado 2025.1 xsim & OOC synthesis logs
├── rtl/
│   ├── common/                # 7 untouched core shared RTL modules
│   ├── front/                 # 2 untouched core Front RTL modules
│   ├── rear/                  # 4 untouched core Rear RTL modules
│   ├── top/                   # Simulation-only dual-FPGA harness (rice_sorter_top.v)
│   ├── wrappers/              # Phase 3.8 baseline board wrappers
│   ├── experimental/          # Phase 3.8/3.9 initial BRAM study
│   └── experimental_p310/     # Phase 3.10 hardened BRAM/SPI/sync wrappers (v2)
├── scripts/                   # Vivado TCL project & PowerShell test scripts
├── sim/                       # 10 core RTL testbenches
└── sim_exp/                   # 4 BRAM equivalence, SPI & wrapper integration TBs
```

---

## Running Simulations & Creating Vivado `2025.1` Projects

Run commands from the repository root (`rice_sorter_fpga/`) with Xilinx Vivado `2025.1` on `PATH`:

### 1. Run All `10` Core Testbenches (`xsim`)
```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\run_all_sims.ps1
```
Expected completion banner: `ALL 10 VIVADO TESTBENCHES COMPLETED.` (`CORE_EXIT_CODE=0`).

### 2. Create Node or Dual-FPGA Vivado Projects
* **Front FPGA Core Project (`top = front_node_top`):**
  ```powershell
  vivado -mode batch -source scripts/create_front_project.tcl -tclargs <PART>
  ```
* **Rear FPGA Core Project (`top = rear_node_top`):**
  ```powershell
  vivado -mode batch -source scripts/create_rear_project.tcl -tclargs <PART>
  ```
  *(Note: Both node scripts intentionally reject `"PENDING"` and require an explicit Xilinx part such as a benchmark `xc7a50tfgg484-1` or `xc7s50csga324-1`.)*
* **Dual-FPGA Simulation Project (`sim top = tb_rice_sorter_top`):**
  ```powershell
  vivado -mode batch -source scripts/create_project.tcl
  ```

---

## Verification Summary (`Vivado 2025.1`)

* **Simulations ([phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log)):** **`14 / 14` testbenches PASSED (`0` failures)** — all `10` core RTL testbenches plus all `4` Phase 3.10 BRAM equivalence, SPI race (`10 ns CS_N` hold), switch sync, and dual-wrapper tests (`28,628`-cycle BRAM golden equivalence with `0` mismatches; `v2_stale = 0` vs. golden `orig_stale = 6` post-reset audit).
* **Out-of-Context Synthesis ([phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log), `xc7a50tfgg484-1` `@ 40 MHz`):** `0` errors, `0` critical warnings:
  * `front_board_wrapper_v2`: `937` LUTs, `904` FFs, `13` `ASYNC_REG`, OOC `WNS = +18.879 ns`.
  * `rear_board_wrapper_bram_v2`: `2,918` LUTs, `2,020` FFs, `1 × RAMB36E1` (`-94.5%` Rear core FFs vs. `34,589` FF golden baseline), `9` `ASYNC_REG`, OOC `WNS = +18.944 ns`.

---

## Hardware Status (`PENDING`)

External hardware specifications **`HW-01` through `HW-12`** (final FPGA part/package, bank `VCCO`, camera PHY/`pclk`, isolated RS-485 transceiver/cabling, solenoid coil ratings, and PSU surge sizing) remain **`PENDING`** PCB selection. Accordingly, no physical `PACKAGE_PIN` assignments, placed-and-routed (`route_design`) timing closure, or bench hardware measurements are claimed. See [FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md) and [FINAL_PROJECT_REPORT.md](FINAL_PROJECT_REPORT.md).
