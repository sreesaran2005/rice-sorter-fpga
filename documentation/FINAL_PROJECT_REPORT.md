# FINAL ACADEMIC PROJECT REPORT

---

## TITLE PAGE *(Fill Placeholders Before Final Print / PDF Export)*

<div align="center">

**`<COLLEGE / UNIVERSITY NAME — PLACEHOLDER>`**  
**`<DEPARTMENT OF ELECTRONICS & COMMUNICATION / VLSI / EMBEDDED SYSTEMS — PLACEHOLDER>`**

<br/>

### **FPGA-BASED FRONT AND REAR LINE SCAN CAMERA SYNCHRONIZATION AND 63-CHANNEL EJECTOR CONTROL FOR A RICE SORTING MACHINE**

*A Project Report Submitted in Partial Fulfillment of the Requirements for the Award of the Degree of*  
**`<BACHELOR OF ENGINEERING / TECHNOLOGY / MASTER OF TECHNOLOGY IN ... — PLACEHOLDER>`**

<br/>

| Field | Academic Submission Entry *(Student to Fill)* |
|---|---|
| **Student Name(s) & Roll No. / USN** | `<STUDENT_1 NAME (ROLL_NO) — PLACEHOLDER>` |
| **Team Members (if applicable)** | `<STUDENT_2 NAME (ROLL_NO) — PLACEHOLDER>` |
| **Internal Guide Name & Designation** | `<GUIDE NAME, DESIGNATION — PLACEHOLDER>` |
| **Head of Department** | `<HOD NAME, DESIGNATION — PLACEHOLDER>` |
| **Academic Year / Semester** | `<2025–2026 / SEMESTER — PLACEHOLDER>` |
| **Report Verification Date** | `2026-12-04` |
| **Design & EDA Toolchain** | Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`), Google Antigravity AI |

</div>

---

## CERTIFICATE *(Institutional Placeholder)*

This is to certify that the project work entitled **"FPGA-Based Front and Rear Line Scan Camera Synchronization and 63-Channel Ejector Control for a Rice Sorting Machine"** is a bonafide record of RTL design, simulation, and synthesis verification carried out by **`<STUDENT NAME(S) & ROLL NO.(S) — PLACEHOLDER>`** under the supervision of **`<GUIDE NAME — PLACEHOLDER>`**, Department of **`<DEPARTMENT NAME — PLACEHOLDER>`**, **`<COLLEGE NAME — PLACEHOLDER>`**, in partial fulfillment for the award of the degree of **`<DEGREE NAME — PLACEHOLDER>`** during the academic year **`<ACADEMIC YEAR — PLACEHOLDER>`**.

| Internal Guide | Head of Department | External Examiner |
|---|---|---|
| `<Signature / Date — PLACEHOLDER>` | `<Signature / Date — PLACEHOLDER>` | `<Signature / Date — PLACEHOLDER>` |
| `<Guide Name & Title>` | `<HOD Name & Title>` | `<Examiner Name & Title>` |

---

## DECLARATION *(Student Placeholder)*

I/We, **`<STUDENT NAME(S) — PLACEHOLDER>`**, hereby declare that this project report is an authentic record of work performed in Verilog HDL and verified exclusively through **Xilinx Vivado `2025.1`** and **Vivado Simulator (`xsim v2025.1.0`)**. All simulation results (`14 / 14` testbenches passed) and Out-of-Context (OOC) synthesis metrics reported herein are directly reproduced from archived Vivado log files. Physical FPGA board fabrication, pin assignment, placed-and-routed hardware timing closure, and optical/pneumatic bench tests have **not** been executed and remain honestly marked as **`PENDING`** external hardware specifications (`HW-01`–`HW-12`).

**Signature(s):** `<STUDENT SIGNATURE(S) — PLACEHOLDER>`  
**Date:** `<DATE — PLACEHOLDER>`  
**Place:** `<CITY / CAMPUS — PLACEHOLDER>`

---

## 1. Abstract

Optical rice sorting machines inspect free-falling grain streams simultaneously from opposing **Front** and **Rear** angles using `4,096`-pixel line scan cameras operating at a fixed **`56.000 µs`** scan line period (`17.857 kHz`), rejecting defective kernels across **`63` parallel pneumatic ejector nozzles** spaced at approximately **`4.2 mm`**. Because opposing sensor modules are mounted across a vibrating sorting chute connected by a **`5 m`** differential cable, timing skew, link bit errors, or post-reset valve glitches cause either false ejection of good grain or missed defects.

This project presents the architecture, RTL design, hardening, and verification of a deterministic **Dual-Xilinx FPGA synchronization and actuation system** clocked at **`40.000 MHz`** (`2,240` clock cycles per scan line). The **Front FPGA** serves as the scan-line synchronization master and front defect processor, generating a unidirectional `SYNC_DIFF` timing bus and transmitting `10.000 Mbps` IEEE 802.3 Manchester-encoded, `CRC-16-CCITT`-protected (`0x1021`) defect frames over a half-duplex `DATA_DIFF` RS-485 pair. The **Rear FPGA** recovers synchronization with a `64.000 µs` link watchdog, returns `ACK`/`NACK` frames, bins local `4,096` rear pixels into `63` channels, aligns and merges Front and Rear defect vectors (`OR`, `AND`, `FRONT`, `REAR`) with missing-frame fail-safe protection, delays decisions across a programmable **`0..511` line (`0..28.616 ms`)** free-fall buffer, and drives `63` parallel valve timing state machines (`7.000 ms` default ON pulse, `5.040 ms` default OFF guard, autonomous `STOP`-drain, and emergency force-off).

All **`10` core RTL testbenches** covering the `14` untouched golden Verilog modules and all **`4` extended Phase 3.10 hardening and BRAM-equivalence testbenches** (**`14 / 14` testbenches total**) passed with zero failures in Vivado Simulator (`xsim v2025.1.0`). Replacing the `512 × 63`-bit flip-flop delay ring (`34,589` FFs, `12,748` LUTs in `rear_node_top`) with a reset-guarded dual-port Block RAM controller (`ejector_control_bram_v2`, `1 × RAMB36E1`) reduced Rear core flip-flops by **`94.50%`** (`1,902` FFs) and LUTs by **`77.93%`** (`2,814` LUTs) with zero functional mismatches across `28,628` active equivalence cycles (`53,570` total simulation cycles). Board-level `24`-bit SPI Mode-0 wrappers reduced raw module port counts from `216` to **`50` pins** (Front) and `372` to **`112` pins** (Rear), achieving `0` errors, `0` critical warnings, and **`WNS >= +18.879 ns`** in Vivado `2025.1` Out-of-Context (OOC) synthesis on benchmark device `xc7a50tfgg484-1` (`@ 40 MHz`). Physical package pinouts (`PACKAGE_PIN`), full place-and-route closure, and hardware bench testing remain strictly **`PENDING`** external hardware definitions (`HW-01`–`HW-12`).

---

## 2. Introduction

Automated optical color sorters are essential in modern grain processing to remove discolored, chalky, damaged, or foreign particles at high throughput. As rice streams descend cleanly past optical sensors in free fall, high-speed line scan cameras capture sequential horizontal slices (`4,096` pixels wide) at microsecond intervals. Because a kernel can rotate arbitrarily during free fall, inspecting only one side risks missing localized surface defects turned away from the camera lens. Dual-sided optical inspection resolves this occlusion by pairing an opposing **Front** camera and **Rear** camera around the grain curtain.

However, synchronizing two spatially separated cameras, transferring compressed `63`-channel per-line defect vectors reliably across `5 m` of factory cabling within `56 µs`, aligning both views to exact scan-line boundaries, and compensating for tens of milliseconds of downward grain flight time exceeds the deterministic timing capability of software polling on general-purpose microcontrollers. Field Programmable Gate Arrays (FPGAs) provide cycle-accurate parallel hardware state machines, deterministic serialization/deserialization, and concurrent `63`-channel pulse timing.

This work implements and verifies a Dual-Xilinx FPGA reference system built in Verilog HDL under **Xilinx Vivado `2025.1`**, organized cleanly into `14` preserved core RTL modules plus non-invasive Phase 3.8–3.10 board wrappers, SPI configuration registers, `ASYNC_REG` switch synchronizers, and a hardened `RAMB36E1` delay memory architecture.

---

## 3. Problem Statement

Designing a production-grade dual-camera rice sorter controller involves four tightly coupled real-time engineering problems:

1. **Line-Accurate Dual-Camera Synchronization (`56.000 µs` Period):** Opposing Front and Rear `4,096`-pixel line scan cameras must expose matching horizontal spatial slices every `56.000 µs` (`17.857 kHz`). Unbounded drift or dropped trigger pulses misregister Front and Rear images of the same falling rice kernel.
2. **Deterministic Communication Over a `5 m` Industrial Link:** Within each `56 µs` line cycle (alongside camera readout), the Front FPGA must transmit a `63`-bit channel defect map, line sequence ID (`LINE_ID`), and `CRC-16-CCITT` checksum over differential RS-485 (`10.000 Mbps` Manchester) and receive a reverse `ACK`/`NACK` response without colliding on the half-duplex bus.
3. **Trajectory Delay & `63`-Channel Actuation Efficiency:** Free-falling grain travels for up to `28.616 ms` (`511` scan lines) between the optical plane and the `63` air ejector nozzles. Implementing a `512 × 63`-bit ring buffer purely in flip-flops consumes `34,589` registers (disqualifying smaller FPGAs such as `xc7s25`), whereas migrating to Block RAM introduces uninitialized post-reset memory hazards unless hardened explicitly.
4. **Safety Interlocks & Pin Consolidation:** Exposing `216`–`372` raw module configuration/debug signals directly onto FPGA pins is impractical on standard packages, while board-level SPI interfaces and mechanical `STOP`/E-stop switches require protection against `CS_N`/clock race conditions, metastability, and contact bounce.

---

## 4. Objectives

The primary objectives of this project are:

1. **Architect a Dual-FPGA Master/Slave System:** Clock both Front and Rear FPGAs at `40.000 MHz` (`25.000 ns` period, `2,240` clocks/line) synchronized via dedicated `SYNC_DIFF` framing (`ARM`, `LINE_SYNC`, `STOP`, and `64 µs` watchdog).
2. **Design Divider-Free `4,096`-Pixel to `63`-Channel Binning:** Convert `4-tap × 8-bit` camera data streams (`25.600 µs` readout) into `63`-bit defect vectors (`Ch0..61`: `65` px; `Ch62`: `66` px) with single-cycle determinism.
3. **Implement Verified `10.000 Mbps` RS-485 Protocol:** Build an IEEE 802.3 Manchester encoder/decoder, `CRC-16-CCITT` (`0x1021`) generator/checker, packet framer/deframer with `100 ns` `DE` guards, and automatic `ACK`/`NACK` + missing-Front fail-safe merging (`OR`, `AND`, `FRONT`, `REAR`).
4. **Optimize Rear Delay Memory Using Hardened BRAM:** Replace the `34,589`-FF golden delay array in a non-invasive variant (`ejector_control_bram_v2`) using `1 × RAMB36E1`, guaranteeing `0` functional mismatches, reset-gated write enable, and zero stale post-reset valve firing.
5. **Consolidate Board I/O & Harden External Interfaces:** Wrap both core nodes behind `24`-bit SPI Mode-0 slaves (`spi_reg_slave_v2`) and `ASYNC_REG` asymmetric switch synchronizers (`ext_input_sync`) while preserving all `14` core RTL modules completely untouched.
6. **Verify Exclusively with Xilinx Vivado `2025.1`:** Validate all `14 / 14` testbenches in `xsim v2025.1.0`, characterize Out-of-Context (OOC) synthesis utilization/slack across Xilinx 7-series parts, and document every unconfirmed physical specification honestly as `PENDING`.

---

## 5. Existing System

Conventional or baseline optical sorter designs typically exhibit one or more of the following limitations:

* **Single-Camera Inspection Systems:** Inspect grain from only one side of the chute, missing cracks or dark spots occluded on the reverse face of falling kernels.
* **Uncoordinated Asynchronous Dual-Board Links:** When Front and Rear boards rely on UART-style byte framing or software interrupts without hardware `SYNC_DIFF` pulses and `LINE_ID` registration, jitter accumulates across lines and degrades dual-view accuracy.
* **Flip-Flop-Heavy Delay Buffers (Golden Baseline `ejector_control.v`):** While functionally clean and single-cycle resettable, storing `512 × 63` delayed defect vectors in distributed flip-flops requires `34,589` FFs, `12,748` LUTs, and `5,716` `F7`/`F8` muxes in `rear_node_top`, overflowing smaller 7-series devices (`xc7s25csga324-1` at `118.5%` FF) and escalating logic routing congestion.
* **Unconsolidated Raw Ports & Legacy Board Wrappers (Phase 3.8–3.9 Audit Findings):**
  * Raw `front_node_top` (`216` bits) and `rear_node_top` (`372` bits) expose too many static thresholds and counters for practical PCB routing.
  * Phase 3.8 `spi_reg_slave.v` dropped bit `23` of writes when `CS_N` deasserted `10 ns` after the 24th `SCK` rising edge (`00a5` observed instead of `01fe`).
  * Phase 3.9 `ejector_control_bram_exp.v` could read un-cleared BRAM rows immediately after a soft reset if residual pre-reset defects remained in the ring (`6` stale triggers observed on the legacy ring after reset).

---

## 6. Proposed System

The proposed architecture resolves every limitation of the existing baseline without modifying any of the `14` golden core RTL modules:

1. **Deterministic Dual-FPGA Synchronization:** Front Master `sync_controller` drives `SYNC_DIFF` (`200 ns` active-LOW pulse every `56.000 µs`, `400 ns` `ARM` lead, `>= 800 ns` `STOP`), while Rear Slave `sync_controller` recovers timing within a `64.000 µs` fault watchdog.
2. **High-Speed Half-Duplex `DATA_DIFF` Link:** Uses `10.000 Mbps` Manchester coding (`HALF_BIT_CLKS = 2` at `40 MHz`) with `0xFE` preamble locking, `16`-bit `CRC-16-CCITT`, configurable expansion fields (`0/16/32/48` bits), `ACK` (`4'hA`) / `NACK` (`4'h5`) feedback, and `data_buffer_63b` fail-safe masking (`failsafe_front_zero`) on packet error.
3. **Hardened `1 × RAMB36E1` Delay Controller (`ejector_control_bram_v2.v`):** Uses Simple Dual-Port BRAM (`RAMB36E1`), `(rst_n && decision_valid)` write gating, and a `10`-bit `valid_fill_cnt` occupancy counter that suppresses stale post-reset ring entries (`v2_stale = 0` vs. golden `orig_stale = 6`), cutting Rear core FFs by `94.50%`.
4. **Consolidated Board Wrappers (`50` Front / `112` Rear Pins) & `v2` Hardening:** `front_board_wrapper_v2` and `rear_board_wrapper_bram_v2` integrate `spi_reg_slave_v2` (eliminating the `10 ns CS_N` race and locking frames at `24` clocks) alongside `ext_input_sync` (`ASYNC_REG` `2-FF` + `1.000 ms` asymmetric debounce, `50 ns` E-stop assertion, and `hw_drv_en` driver interlock).

---

## 7. Block Diagram

The end-to-end dual-FPGA system block diagram below illustrates signal flow between the Front Camera Master node, Rear Camera Slave & Ejector Controller node, `5 m` RS-485 link, SPI host interface, and pneumatic actuation stage (refer to [FINAL_SYSTEM_ARCHITECTURE.md](FINAL_SYSTEM_ARCHITECTURE.md) for register-level details):

```mermaid
flowchart LR
    FC["Front Camera 4096 px (HW-04..07 PENDING)"] -->|pix_data_4tap 32b + pix_valid| F_BIN
    F_CORE -->|cam_line_trig 56 us| FC

    subgraph FRONT["Front FPGA Node (front_board_wrapper_v2)"]
        direction TB
        F_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        F_SYNC["ext_input_sync (run/ack/test debounce)"]
        F_BIN["pixel_binner_63ch (4096 px -> 63 ch)"]
        F_CORE["front_node_top + front_camera_master"]
        F_TX["rs485_tx (10 Mbps Manch + CRC16)"]
        F_SPI --> F_CORE
        F_SYNC --> F_CORE
        F_BIN --> F_CORE
        F_CORE --> F_TX
    end

    F_CORE -->|"Pair 1: SYNC_DIFF (Unidirectional Master -> Slave, 5 m)"| R_CORE
    F_TX <-->|"Pair 2: DATA_DIFF (Half-Duplex 10 Mbps Manchester + ACK/NACK, 5 m)"| R_RX

    subgraph REAR["Rear FPGA Node (rear_board_wrapper_bram_v2)"]
        direction TB
        R_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        R_ESTOP["ext_input_sync (force_ejector_off 50 ns)"]
        R_RX["rs485_rx + rear_camera_slave"]
        R_BIN["pixel_binner_63ch (4096 px -> 63 ch)"]
        R_BUF["data_buffer_63b (OR/AND/FRONT/REAR + Fail-Safe)"]
        R_EJ["ejector_control_bram_v2 (1 x RAMB36E1 + 63 Valve FSMs)"]
        R_CORE["rear_node_top_bram_v2"]
        R_SPI --> R_CORE
        R_ESTOP --> R_CORE
        R_RX --> R_BUF
        R_BIN --> R_BUF
        R_BUF --> R_EJ
        R_EJ --> R_CORE
    end

    RC["Rear Camera 4096 px (HW-04..07 PENDING)"] -->|pix_data_4tap 32b + pix_valid| R_BIN
    R_CORE -->|cam_line_trig 56 us| RC
    R_CORE -->|"ejector_out[62:0] (63 ch)"| VALVES["63-Ch Solenoid Driver Stage (HW-10..12 PENDING)"]
    R_CORE -->|"hw_drv_en + Ext NC E-Stop"| VALVES
```

---

## 8. Hardware Architecture

### 8.1 Confirmed System Parameters vs. Pending PCB Decisions

| Subsystem | Confirmed / Provisional Architecture Specification | Hardware Status |
|---|---|---|
| **System Clock & Scan Timing** | `40.000 MHz` (`25.000 ns` period); `LINE_PERIOD_CLKS = 2240` (`56.000 µs`); `line_end_pulse` at cycle `2224` (`55.600 µs`) | Confirmed in RTL |
| **Provisional Camera Interface** | `4-tap × 8-bit` synchronous bus (`32b` + `pix_valid` = `1,024` clks = `25.600 µs` readout) + `cam_line_trig` (`200 ns`) | Provisional (`HW-04`–`HW-07` `PENDING`) |
| **RS-485 `5 m` Dual-Pair Link** | Pair 1 `SYNC_DIFF` (unidirectional); Pair 2 `DATA_DIFF` (`10.000 Mbps`, `120 Ω` differential termination, `20–50 Mbps` PHY) | Concept Verified (`HW-08`–`HW-09` `PENDING`) |
| **Ejector Array & Drive** | `63` channels (`~4.2 mm` pitch), `0..511` line delay (`0..28.616 ms`), `7.000 ms` ON / `5.040 ms` OFF guard + flyback/interlock | RTL Ready (`HW-10`–`HW-12` `PENDING`) |
| **Wrapper I/O Footprint** | Front `front_board_wrapper_v2`: **`50` user pins** (from `216`); Rear `rear_board_wrapper_bram_v2`: **`112` user pins** (from `372`) | Verified in RTL (`PACKAGE_PIN` `PENDING`) |
| **Control Interface (`SPI`)** | `24`-bit SPI Mode 0 (`CPOL=0, CPHA=0`, `SCK <= 2.0 MHz`, `t_CS_hold >= 10 ns`, `187 ns` MISO margin) | Hardened (`spi_reg_slave_v2`) |
| **Target Xilinx 7-Series Device** | Benchmark `xc7a50tfgg484-1` (`250` IOBs); candidate fit confirmed on `XC7S50`, `XC7A35T`, `XC7A50T`, `XC7A100T` | `HW-01`–`HW-03` `PENDING` |

### 8.2 Node-Level Hardware Integration Summary

* **Front Node ([front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v)):** Receives `clk_40m`, `rst_n`, `pix_valid`, `pix_data_4tap[31:0]`, `data_rs485_rxd`, `4`-wire SPI, and `3` debounced switches (`run_enable_pin`, `ack_enable_pin`, `test_mode_pin`); outputs `cam_line_trig`, `sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `spi_miso`, and status LEDs (`sync_running`, `link_ok`, `link_fault`). Raw core I/O was accurately reconciled at `216` bits (`161` in + `55` out).
* **Rear Node ([rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)):** Phase 3.8 corrected earlier Phase 3.4 undercounts (`79`/`185`) to the true raw `rear_node_top` count of `372` bits (`190` in + `182` out). The board wrapper condenses configuration and telemetry via `spi_reg_slave_v2` to `112` user pins, adds `force_ejector_off` (`ext_input_sync` `50 ns` trip / `1 ms` release debounce), and outputs `ejector_out[62:0]` plus registered fail-safe `hw_drv_en` (to be externally ANDed with a hardwired NC E-stop loop).
* **Open External Hardware Specifications (`HW-01`–`HW-12`):** Detailed in [FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md); no board vendor, pin assignment, camera model, RS-485 transceiver part number, or solenoid BOM is fabricated.

---

## 9. Methodology

The project followed a disciplined multi-phase verification-first hardware engineering methodology using **only** Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`), and Google Antigravity AI:

1. **Baseline Preservation & Regression (Phases 3.1–3.2):** Validated all `14` core Verilog RTL files and automated all `10` core testbenches via [run_all_sims.ps1](../scripts/run_all_sims.ps1) alongside provisional Front/Rear TCL scripts and pin-free XDC templates.
2. **Subsystem Architecture & Link Budgeting (Phases 3.3–3.6):** Derived `56 µs` line timing budgets across `25.6 µs` camera capture, `12.0–15.2 µs` forward Manchester transmission, `250 ns` RS-485 turnaround, and `4.8 µs` reverse ACK, plus `63`-channel pneumatic duty/protection models.
3. **FPGA Feasibility & Wrapper Integration (Phases 3.7–3.8):** Queried 7-series resource capacities directly inside Vivado `2025.1`, audited exact RTL bit widths (`216` Front, `372` Rear, `557` simulation harness), and isolated SPI pin-reduction wrappers in `rtl/wrappers/` and initial BRAM prototypes in `rtl/experimental/`.
4. **Equivalence & Safety Hardening (Phases 3.9–3.10):** Tested BRAM equivalence across `63` channels, identified two subtle hardware bugs (`10 ns CS_N` hold write loss in SPI `v1`; post-reset stale ring entries in BRAM `exp`), engineered hardened `v2` modules in [rtl/experimental_p310/](../rtl/experimental_p310), and proved resolution via dedicated fault-injection testbenches ([sim_exp/](../sim_exp)).
5. **Final Academic Audit & Freeze (Phase 3.11):** Re-verified all `14 / 14` simulations ([phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log)), confirmed untouched `02-12-2026` core RTL timestamps, and compiled the final documentation package.

---

## 10. Implementation

### 10.1 Module Inventory & Separation Policy

* **Untouched Core RTL (`14` Modules — Zero Modifications):**
  * `rtl/common/`: `crc16_ccitt.v`, `manchester_enc.v`, `manchester_dec.v`, `rs485_tx.v`, `rs485_rx.v`, `sync_controller.v`, `pixel_binner_63ch.v`
  * `rtl/front/`: `front_camera_master.v`, `front_node_top.v`
  * `rtl/rear/`: `rear_camera_slave.v`, `data_buffer_63b.v`, `ejector_control.v`, `rear_node_top.v`
  * `rtl/top/`: `rice_sorter_top.v` *(dual-FPGA simulation-only top)*
* **Phase 3.10 Hardened Integration Baseline (`rtl/experimental_p310/`):**
  * `spi_reg_slave_v2.v`, `ext_input_sync.v`, `ejector_control_bram_v2.v`, `rear_node_top_bram_v2.v`, `front_board_wrapper_v2.v`, `rear_board_wrapper_bram_v2.v`

### 10.2 Key Algorithmic & Protocol Details

* **Divider-Free `63`-Channel Binning ([pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v)):** Tracks sequential pixel boundaries in `clk_40m` without DSP dividers: channels `0..61` cover `65` pixels each ($62 \times 65 = 4,030$), channel `62` covers `66` pixels ($4,096$ total). Any tap byte `>= defect_thresh` sets the corresponding bit in `defect_vec_63b`.
* **Manchester & `RS-485` Framing ([rs485_tx.v](../rtl/common/rs485_tx.v), [rs485_rx.v](../rtl/common/rs485_rx.v)):** Forward frames carry `8b` `0xFE` preamble + `8b` `Ctrl` + `8b` `LineID` + `64b` `{1'b0, defect_63b}` + `0/16/32/48b` expansion + `16b` `CRC-16-CCITT` (`104..152` bits = `10.4..15.2 µs`). Reverse frames carry `8b` `0xFE` + `8b` `AckStatus` (`4'hA` / `4'h5`) + `8b` `EchoLineID` + `16b` `CRC-16` (`48` bits = `4.8 µs`), bracketed by `100 ns` `DE` lead/hold guards and `250 ns` Rear turnaround.
* **Hardened BRAM Stale Guard ([ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v)):** Gates synchronous BRAM writes with `(rst_n && decision_valid)` and uses a `10`-bit `valid_fill_cnt` (`0..512`) so `slot_is_valid = (flight_delay_lines == 0) || (valid_fill_cnt >= flight_delay_lines)`, masking unread ring locations after reset in zero extra latency cycles.
* **Hardened SPI Register Maps ([spi_reg_slave_v2.v](../rtl/experimental_p310/spi_reg_slave_v2.v)):**
  * *CS_N Hold Fix:* `frame_reset = cs_sync[1] && !sck_rising` ensures bit `23` commits cleanly even if `CS_N` rises `10 ns` after the 24th `SCK` edge; `frame_done` locks out spurious clocks beyond `24` edges.
  * *Front Registers (`6'h00..6'h0B`):* Soft overrides (`0x00`), threshold/expansion (`0x01`), live status (`0x08`), `tx_frame_cnt`/`ack_ok_cnt`/`ack_err_cnt` (`0x09..0x0B`).
  * *Rear Registers (`6'h00..6'h0F`):* Merge mode / fail-safe / soft E-stop / W1C `update_seen_flag` (`0x00`), threshold (`0x01`), `flight_delay_lines[8:0]` (`0x02`), `pulse_on_lines[9:0]` (`0x03`), `close_guard_lines[9:0]` (`0x04`), status including `hw_drv_en` (`0x08`), RX counters (`0x09..0x0B`), and `63`-bit `merged_defect_snap` (`0x0C..0x0F`).

---

## 11. Simulation Results (`14 / 14` PASS — Vivado `xsim v2025.1.0`)

All `14` testbenches executed cleanly after the final repository organization and are archived in [phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log):

### 11.1 Core RTL Suite (`10 / 10` PASS — `CORE_EXIT_CODE=0`)

| # | Testbench | Target Module(s) | Sim Time (`$finish`) | Verified Output & Key Check | Result |
|---:|---|---|---:|---|---|
| 1 | `tb_crc16_ccitt` | `crc16_ccitt.v` | `5,076 ns` | `TB_CRC16_CCITT: ALL TESTS PASSED` (single-bit error residual `0xb861`) | **PASS** |
| 2 | `tb_manchester` | `manchester_enc.v`, `manchester_dec.v` | `23,162.5 ns` | `TB_MANCHESTER: ALL TESTS PASSED` (`10 Mbps`, stuck-low fault detected) | **PASS** |
| 3 | `tb_rs485_link` | `rs485_tx.v`, `rs485_rx.v` | `85,037.5 ns` | `TB_RS485_LINK: ALL TESTS PASSED` (CRC error injection detected) | **PASS** |
| 4 | `tb_sync_controller` | `sync_controller.v` | `390,600 ns` | `TB_SYNC_CONTROLLER: ALL TESTS PASSED` (`56 µs` lock, `64 µs` watchdog, `STOP`) | **PASS** |
| 5 | `tb_pixel_binner_63ch` | `pixel_binner_63ch.v` | `25,738.5 ns` | `TB_PIXEL_BINNER_63CH: ALL TESTS PASSED` (`4096` px $\rightarrow$ `63` ch mapping) | **PASS** |
| 6 | `tb_data_buffer_63b` | `data_buffer_63b.v` | `426 ns` | `TB_DATA_BUFFER_63B: ALL TESTS PASSED` (`OR`/`AND`/`FRONT`/`REAR` + fallback) | **PASS** |
| 7 | `tb_ejector_control` | `ejector_control.v` | `160,800 ns` | `TB_EJECTOR_CONTROL: ALL TESTS PASSED` (`7 ms` ON, `5.04 ms` OFF, E-stop) | **PASS** |
| 8 | `tb_front_camera_master` | `front_camera_master.v` | `4,075 ns` | `TB_FRONT_CAMERA_MASTER: ALL TESTS PASSED` (`8`-error `link_fault` flag) | **PASS** |
| 9 | `tb_rear_camera_slave` | `rear_camera_slave.v` | `2,275 ns` | `TB_REAR_CAMERA_SLAVE: ALL TESTS PASSED` (CRC error NACK generation) | **PASS** |
| 10 | `tb_rice_sorter_top` | `rice_sorter_top.v` | `350,866.567 ns` | `TB_RICE_SORTER_TOP: ALL SYSTEM TESTS PASSED` (CRC fault fallback + `STOP`-drain) | **PASS** |

### 11.2 Hardening, BRAM Equivalence & Wrapper Suite (`4 / 4` PASS — `TB_EXIT=0`)

| # | Testbench | Target Module(s) | Sim Time (`$finish`) | Quantitative Verification Result | Result |
|---:|---|---|---:|---|---|
| 11 | `tb_spi_and_safety_audit` | `spi_reg_slave_v2.v`, `ext_input_sync.v` | `183,612.5 ns` | `2 MHz` R/W `0155` (`min_miso_setup=187 ns`); `4 MHz` `00a5` (`63 ns`); `10 ns CS_N` hold: legacy `=00a5` (dropped) vs. `v2=01fe` (FIXED) | **PASS (`0`)** |
| 12 | `tb_ejector_bram_equiv` | `ejector_control_bram_v2.v` vs. Golden FF | `1,339,250 ns` | `errs=0` across `28,628`-cyc golden sweep; post-reset stale audit: `orig_stale=6` vs. `v2_stale=0`, `first_post_rst_ch2_fired=1` (`53,570` total cyc) | **PASS (`0`)** |
| 13 | `tb_wrapper_and_spi` | `front_board_wrapper_v2.v`, `rear_board_wrapper_bram_v2.v` | `298,210 ns` | Full SPI register read/write, telemetry snapshot, `hw_drv_en`, E-stop & `STOP`-drain | **PASS (`0`)** |
| 14 | `tb_dual_fpga_bram_wrapper` | Dual `v2` Wrappers (`SYNC_DIFF` + `DATA_DIFF`) | `533,415 ns` | `rx_ok=5`, `rx_err=1` (injected corruption rejected cleanly), full end-to-end actuation | **PASS (`0`)** |

---

## 12. Synthesis Results (Vivado `2025.1` Out-of-Context)

> **Important Verification Distinction:** All utilization and timing numbers below were generated via **Vivado `2025.1` Out-of-Context (OOC) Synthesis** (`synth_design -mode out_of_context`) on benchmark device **`xc7a50tfgg484-1`** (`-1`, `clk_40m = 40.000 MHz` / `25.000 ns`). **They do NOT constitute physical place-and-route (`opt_design`, `place_design`, `route_design`) timing closure or physical board/hardware verification**, which remain **`PENDING`** final pinout and PCB selection (`HW-01`–`HW-12`).

### 12.1 Resource Utilization & Timing Summary (`xc7a50tfgg484-1`, `40.000 MHz` OOC)

Data sourced verbatim from [phase3_9_vivado_synthesis.log](../reports/phase3_9_vivado_synthesis.log) and [phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log):

| Build Target | Slice LUTs (`32,600`) | Slice FFs (`65,200`) | `RAMB36E1` (`75`) | `ASYNC_REG` | OOC WNS (`25 ns`) | OOC WHS | OOC WPWS | Errors / Crit |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `front_board_wrapper_v2` | `937` (`2.87%`) | `904` (`1.39%`) | `0` (`0.00%`) | `13` | **`+18.879 ns`** (`0/1685`) | `+0.014 ns` | `+12.000 ns` | `0 / 0` |
| `rear_node_top` (Golden FF) | `12,748` (`39.10%`) | `34,589` (`53.05%`) | `0` (`0.00%`) | `—` | `+17.528 ns` (`0/68974`) | `+0.258 ns` | `+12.000 ns` | `0 / 0` |
| `rear_node_top_bram_v2` | `2,814` (`8.63%`) | `1,902` (`2.92%`) | **`1`** (`1.33%`) | `0` | **`+19.184 ns`** (`0/3682`) | `+0.258 ns` | `+12.000 ns` | `0 / 0` |
| `rear_board_wrapper_bram_v2` | `2,918` (`8.95%`) | `2,020` (`3.10%`) | **`1`** (`1.33%`) | `9` | **`+18.944 ns`** (`0/3883`) | `+0.014 ns` | `+12.000 ns` | `0 / 0` |

* **BRAM Savings (`rear_node_top` vs. `rear_node_top_bram_v2`):** Eliminates `32,687` FFs (`-94.50%`), `9,934` LUTs (`-77.93%`), and `5,716` `F7`/`F8` muxes via `1 × RAMB36E1` (`SDP`, `72b` width, Vivado min period `2.944 ns`).

### 12.2 Xilinx 7-Series Candidate Device Feasibility ([phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log))

| Part Number | User IOBs | LUTs | FFs | `36Kb` BRAMs | Golden FF Rear Fit (`34,589` FF) | Hardened BRAM `v2` (`2,020` FF, `112` I/O) |
|---|---:|---:|---:|---:|:---:|:---:|
| `xc7s25csga324-1` | `150` | `14,600` | `29,200` | `45` | **Disqualified** (`118.5%` FF) | Fits (`6.9%` FF, `112/150` IOB) |
| `xc7s50csga324-1` | `210` | `32,600` | `65,200` | `75` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/210` IOB) |
| `xc7s50fgga484-1` | `250` | `32,600` | `65,200` | `75` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/250` IOB) |
| `xc7a35tfgg484-1` | `250` | `20,800` | `41,600` | `50` | Fits (`83.1%` FF) | Fits (`4.9%` FF, `112/250` IOB) |
| `xc7a50tfgg484-1` *(bench)* | `250` | `32,600` | `65,200` | `75` | Fits (`53.1%` FF) | Fits (`3.1%` FF, `112/250` IOB) |
| `xc7a100tfgg484-1` | `285` | `63,400` | `126,800` | `135` | Fits (`27.3%` FF) | Fits (`1.6%` FF, `112/285` IOB) |

---

## 13. Limitations

1. **No Physical Implementation or Hardware Validation:** Because `HW-01`–`HW-12` remain `PENDING`, no final FPGA part/package is locked, all `.xdc` `PACKAGE_PIN` lines remain commented out, full Vivado `place_design`/`route_design` timing closure has not been run, and no oscilloscope, optical camera, or pneumatic valve bench testing has been performed.
2. **Behavioral External Device Models in `xsim`:** Simulations exercise verified RTL against deterministic `4-tap × 8-bit @ 40 MHz` stimulus and modeled RS-485 bit errors; real transceiver propagation delays (`t_DZ`, `t_PLH`/`t_PHL`), differential skew across `5 m` cables, and inductive valve transients await hardware prototyping.
3. **Provisional SPI Clock Ceiling (`<= 2.0 MHz`):** Single-clock `40 MHz` oversampling in `spi_reg_slave_v2` limits reliable board SPI speed to `<= 2.0 MHz` (`187 ns` MISO setup margin vs. `63 ns` at `4.0 MHz`).
4. **Synchronous Camera Clock Assumption:** `pixel_binner_63ch` assumes pixel taps are synchronous to `clk_40m`; if final cameras output an independent `pclk`, an asynchronous CDC FIFO is required.

---

## 14. Future Scope

1. **Resolve Open Hardware Register (`HW-01`–`HW-12`):** Select final FPGA part (`XC7S50` or `XC7A50T` recommended for headroom), camera optical/electrical interface (`Camera Link` / `LVDS` / `CMOS`), isolated `20–50 Mbps` RS-485 transceivers, and `12/24 VDC` solenoid driver ICs/MOSFETs with thermal/PSU surge budgeting ([FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md)).
2. **Finalize `.xdc` Constraints & Full Vivado Bitstream Closure:** Assign verified `PACKAGE_PIN`, `IOSTANDARD`, `CFGBVS`, `PUDC_B`, and `set_input_delay`/`set_output_delay` constraints, and close static timing via full `opt_design`, `place_design`, and `route_design`.
3. **Optional Async Camera CDC & Controlled Core Adoption:** Insert an asynchronous dual-clock pixel FIFO ahead of `pixel_binner_63ch` if `pclk != clk_40m`, and formally promote `ejector_control_bram_v2` once PCB bring-up confirms parity.
4. **Physical Prototype Bench Characterization:** Measure `5 m` `10.000 Mbps` RS-485 eye diagrams under motor/solenoid EMI, characterize `63`-nozzle pneumatic response/flyback clamping, and test the hardwired normally-closed E-stop contactor loop.

---

## 15. Conclusion

The Rice Sorting Machine Dual-FPGA synchronization and `63`-channel ejector control architecture achieves deterministic microsecond coordination across opposing line scan cameras without modifying any of the `14` golden core Verilog modules. Comprehensive verification in **Xilinx Vivado `2025.1`** confirmed **`14 / 14` passing testbenches** across protocol framing, `CRC-16-CCITT` fault injection, `STOP`-drain, SPI `10 ns CS_N` hold hardening, and `RAMB36E1` equivalence/reset safety, while Out-of-Context synthesis demonstrated **`0` errors**, **`WNS >= +18.879 ns` at `40.000 MHz`**, and a **`94.50%` Rear register reduction** (`34,589` $\rightarrow$ `1,902` FFs). With open physical parameters (`HW-01`–`HW-12`) and institutional front-matter placeholders clearly documented, the repository is completely organized and ready for academic submission.

---

## 16. References & Repository Deliverables

1. **Primary Verification & Simulation Evidence:** [phase3_11_final_simulation.log](../reports/phase3_11_final_simulation.log), [FINAL_VERIFICATION_REPORT.md](FINAL_VERIFICATION_REPORT.md)
2. **Vivado `2025.1` OOC Synthesis & Feasibility Logs:** [phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log), [phase3_9_vivado_synthesis.log](../reports/phase3_9_vivado_synthesis.log), [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)
3. **Architecture & Hardware Tracking:** [FINAL_SYSTEM_ARCHITECTURE.md](FINAL_SYSTEM_ARCHITECTURE.md), [FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md)
4. **Repository Guide & Submission Checklist:** [README.md](../README.md), [PROJECT_FILE_STRUCTURE.md](PROJECT_FILE_STRUCTURE.md), [FINAL_SUBMISSION_CHECKLIST.md](FINAL_SUBMISSION_CHECKLIST.md)
