# Master Hardware Specification Register (Phase 3.7)

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Phase:** 3.7 — Hardware Specification Closure & Xilinx FPGA Feasibility  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **MASTER CLOSURE BASELINE** — Confirmed RTL/system parameters are locked; unconfirmed board/electrical/mechanical specifications remain strictly **`PENDING`**. No hardware values are invented.

---

## 1. Confirmed System & RTL Baseline (Phases 1 – 3.6)

All parameters below are **confirmed** from the problem statement and the 14 untouched Verilog RTL modules verified across all 10 Vivado `xsim v2025.1.0` testbenches ([phase3_2_sim_run.log](../reports/phase3_2_sim_run.log)):

| Category | Parameter | Confirmed Value | RTL / Doc Source |
|---|---|---|---|
| **Architecture** | Dual-node FPGA topology | Front FPGA (`front_node_top`, Camera Master) + Rear FPGA (`rear_node_top`, Camera Slave & Ejector Controller) | [front_node_top.v](../rtl/front/front_node_top.v), [rear_node_top.v](../rtl/rear/rear_node_top.v) |
| **System Clock** | Nominal FPGA clock | `40.000 MHz` (`25.000 ns` period; `clk_40m`) | `LINE_PERIOD_CLKS = 2240` in both tops |
| **Line Timing** | Scan line interval | `56.000 µs` (`2,240 × 25 ns`); `line_end_pulse` at `55.6 µs` (clk `2224`) | [sync_controller.v](../rtl/common/sync_controller.v) |
| **Camera Sensor** | Line resolution | `4,096` pixels per line (`PIXELS_PER_LINE = 4096`) | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v) |
| **Ejector Array** | Channel count & pitch | `63` pneumatic ejector channels (`~4.2 mm` nozzle spacing; `Ch 0..61` = `65 px`, `Ch 62` = `66 px`) | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v), [ejector_control.v](../rtl/rear/ejector_control.v) |
| **RS-485 Link** | Physical medium & pairs | `5 m` cable, `2` differential pairs: Pair 1 `SYNC_DIFF` (unidir), Pair 2 `DATA_DIFF` (half-duplex) | [rs485_architecture.md](../hardware/communication/rs485_architecture.md) |
| **RS-485 Data Rate** | Baud & encoding | `10.000 Mbps` IEEE 802.3 Manchester (`HALF_BIT_CLKS = 2`, `50 ns` half-bit) | [manchester_enc.v](../rtl/common/manchester_enc.v), [manchester_dec.v](../rtl/common/manchester_dec.v) |
| **Error Detection** | Packet integrity check | `CRC-16-CCITT` (`0x1021`, init `0xFFFF`, MSB-first; `0x0000` residual) + `8-bit` `LINE_ID` + ACK/NACK (`4'hA`/`4'h5`) | [crc16_ccitt.v](../rtl/common/crc16_ccitt.v), [rs485_rx.v](../rtl/common/rs485_rx.v) |
| **Ejector Timing** | Flight delay & pulse FSM | Max programmable flight delay `511 × 56 µs = 28.616 ms`; default ON `125` lines (`7.000 ms`, spec `≥ 6 ms`); default OFF guard `90` lines (`5.040 ms`, spec `≥ 5 ms`) | [ejector_control.v](../rtl/rear/ejector_control.v), [phase3_5_verification_report.md](phase3_5_verification_report.md) |
| **Fault Safety** | Failsafe shutdown paths | Sync watchdog `64 µs` (`2560` clks) + external `force_ejector_off` $\rightarrow$ `force_all_off`; autonomous `STOP`-drain (`56 µs` tick) closes open valves | [rear_node_top.v](../rtl/rear/rear_node_top.v), [ejector_control.v](../rtl/rear/ejector_control.v) |

---

## 2. Master Unconfirmed Hardware Specification Register (`HW-01` – `HW-12`)

This register consolidates all hardware specifications across Phases 3.1 – 3.6 using the standardized Phase 3.7 `HW-01`..`HW-12` numbering. *(See Section 3 for the cross-walk to Phase 3.2 numbering where items were split or merged.)*

| ID | Specification Item | Confirmed Value | Source Document(s) | Pending Information | Engineering Impact | Blocks Final Hardware Design? |
|---|---|---|---|---|---|---|
| **`HW-01`** | **FPGA part number and package** *(incl. board/SoM vs. custom carrier form factor)* | **PENDING** *(Vivado OOC feasibility benchmarked on `xc7a50tfgg484-1` — not final)* | [hardware_specification_register.md](hardware_specification_register.md), [create_front_project.tcl](../scripts/create_front_project.tcl), [create_rear_project.tcl](../scripts/create_rear_project.tcl), [rear_fpga_component_requirements.md](../hardware/rear_fpga/rear_fpga_component_requirements.md) | Exact Front & Rear Xilinx part numbers (e.g. Spartan-7 vs. Artix-7 vs. Zynq-7000), package (`CSGA324`, `FTG256`, `FGGA484`/`FGG484`), whether Front/Rear share one part, and COTS dev board/SoM vs. custom PCB | Vivado OOC synthesis (`Section 3` of feasibility report) shows `rear_node_top` currently uses **`34,605` FFs and `12,701` LUTs**, which exceeds smaller parts like `xc7s25` (`29,200` FFs) without BRAM/SRL refactoring; package determines `150–285` HR I/Os, `PUDC_B` pin, `VCCINT`/`VCCBRAM`/`VCCAUX` rails, and final `.xdc` pinouts | **YES** (Blocks Vivado synthesis/impl scripts, pinout `.xdc`, power tree, PCB layout) |
| **`HW-02`** | **FPGA speed grade** | **PENDING** *(Provisionally checked at `-1` slowest industrial/commercial grade)* | [hardware_specification_register.md](hardware_specification_register.md), [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md) | Exact speed grade (`-1`, `-2`, `-3`) and temperature grade (`C` commercial vs. `I` industrial) | `-1` closes `40 MHz` (`25 ns`) core logic easily; `-2` becomes valuable only if `HW-04`/`HW-06` requires high-speed `ISERDESE2` (`≥ 400–800 Mbps` LVDS/Sub-LVDS camera deserialization) or `20+ Mbps` RS-485 | **YES** (Blocks exact Vivado part string & `ISERDESE2` timing closure) |
| **`HW-03`** | **FPGA I/O bank voltage (`VCCO`)** | **PENDING** | [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md), [rear_fpga_io_list.md](../hardware/rear_fpga/rear_fpga_io_list.md), [63_channel_driver_detailed_analysis.md](../hardware/ejector_driver/63_channel_driver_detailed_analysis.md) | Target `VCCO` per bank: clock/config bank (`Bank 0/14`), RS-485 bank, camera bank (`3.3V` HR vs. `2.5V` `LVDS_25` vs. `1.8V` Sub-LVDS), and `63`-ch ejector banks (`3.3V` preferred) | Dictates legal Vivado `IOSTANDARD`, `PUDC_B` tie-off voltage, whether level translators are needed for RS-485/ejector drivers, and power-sequencing regulators | **YES** (Blocks `.xdc` `IOSTANDARD`, level shifters, driver stage, power rails) |
| **`HW-04`** | **Camera model and physical interface** | **PENDING** | [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md), [rear_fpga_hardware_architecture.md](../hardware/rear_fpga/rear_fpga_hardware_architecture.md) | Exact Front & Rear `4096`-px line-scan camera make/model and electrical link (`Camera Link` Base/Medium MDR26, direct `LVDS_25`/`Sub-LVDS`, Parallel CMOS, CoaXPress, or GigE) | Determines external front-end hardware (Channel Link deserializer vs. direct `ISERDESE2` vs. header), FPGA pin count (`~7–35` pins), `VCCO` (`2.5V`/`1.8V`/`3.3V`), and `USE_PIXEL_BINNER` (`1` vs. `0`) | **YES** (Blocks camera connector, deserializer IC, bank voltage, and PCB front-end) |
| **`HW-05`** | **Pixel bit depth and color format** | **PENDING** *(RTL default: `8-bit` monochrome, `PIX_BITS=8`)* | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v), [hardware_specification_register.md](hardware_specification_register.md) | Monochrome vs. RGB / RGB+NIR channels and bit depth (`8`, `10`, or `12` bits/pixel/channel) | Controls tap bus width per pixel (`32-bit` for `4×8b` vs. `96-bit` for `4×24b` RGB), Camera Link chip-to-FPGA lane mapping, and threshold logic complexity | **YES** (Blocks bus width sizing & optical front-end wrapper) |
| **`HW-06`** | **Camera tap count and pixel clock** | **PENDING** *(RTL provisional baseline: `4-tap @ 40 MHz` = `25.6 µs`)* | [hardware_specification_register.md](hardware_specification_register.md), [phase3_5_verification_report.md](phase3_5_verification_report.md) | Parallel tap count (`1 / 2 / 4 / 8`) and native sensor pixel clock frequency & sync relationship to `40 MHz` | `1-tap @ 40 MHz` (`102.4 µs`) fails `56 µs` line period; `2-tap @ 40 MHz` (`51.2 µs`) starves `10 Mbps` RS-485 (`12.2 µs`); async `pclk` requires dual-clock BRAM CDC FIFO + MMCM | **YES** (Blocks `pclk` timing closure, CDC FIFO need, and RS-485 baud margin check) |
| **`HW-07`** | **Camera trigger (`EXSYNC`) electrical level** | **PENDING** *(RTL output: `cam_line_trig`, `25 ns` active-HIGH pulse)* | [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md), [rear_fpga_hardware_architecture.md](../hardware/rear_fpga/rear_fpga_hardware_architecture.md) | Camera trigger input standard (`3.3V` CMOS, `5V` TTL, `RS-422` diff, `24V` opto, or Camera Link `CC1`) and minimum pulse width requirement (`≥ 25 ns` vs. longer) | Selects trigger buffer IC (`RS-422` driver vs. level shifter vs. opto driver) and external/RTL pulse stretcher if camera needs `> 25 ns` `EXSYNC` | **YES** (Blocks camera trigger driver schematic & connector pinout) |
| **`HW-08`** | **RS-485 transceiver and isolation requirement** | **PENDING** *(RTL interface confirmed: `4` pins/node, `≥ 20–50 Mbps` target PHY)* | [rs485_component_requirements.md](../hardware/communication/rs485_component_requirements.md), [rs485_timing_analysis.md](../hardware/communication/rs485_timing_analysis.md) | Whether `5 m` link requires galvanic isolation (`2.5–5 kVrms` isolated transceiver + isolated DC-DC) or unified star-ground non-isolated `3.3V` transceiver; exact PHY speed/skew (`< 5 ns` skew, `t_DZ ≤ 70 ns`) | Determines isolated DC-DC rail `P4` (`ISO_VCC_485`), transceiver footprint, common-mode tolerance across `5 m`, and Manchester `[3..5]` edge budget | **YES** (Blocks RS-485 transceiver IC, isolated DC-DC, and grounding split) |
| **`HW-09`** | **5-metre cable type, impedance, connector and shield grounding** | **PENDING** *(Target: `2` twisted pairs, `100 Ω` or `120 Ω` shielded)* | [rs485_wiring_diagram.md](../hardware/communication/rs485_wiring_diagram.md), [rs485_component_requirements.md](../hardware/communication/rs485_component_requirements.md) | Exact cable (`Cat5e/Cat6 SF/UTP` `100 Ω` vs. `120 Ω` industrial RS-485), connector (`RJ45`, `M12`, `DB9`, terminal block), and shield earthing (`direct clamp` vs. `1 MΩ || 4.7 nF` RC bond) | Sets matched termination resistors (`R_T = 100 Ω` vs. `120 Ω`), fail-safe bias divider values, connector footprint, and `~25 ns` `5 m` propagation verification | **YES** (Blocks cable assembly drawing, `R_T` values, connector footprint) |
| **`HW-10`** | **Solenoid coil voltage and current** *(+ driver isolation preference)* | **PENDING** *(Candidate bus `12 VDC` or `24 VDC`; driver topology unchosen)* | [63_channel_driver_detailed_analysis.md](../hardware/ejector_driver/63_channel_driver_detailed_analysis.md), [ejector_protection_design.md](../hardware/ejector_driver/ejector_protection_design.md), [driver_topology_comparison.md](../hardware/ejector_driver/driver_topology_comparison.md) | Valve datasheet (`V_SOL`, `R_coil`, peak/hold `I_coil`, `L_coil`, peak-and-hold requirement) and driver isolation (`Opto-isolated` vs. `Smart IC` vs. `Direct MOSFET`) | Governs MOSFET `V_DS`/`I_D`/`R_DS(on)` or smart-driver IC thermal rating, fast Zener flyback voltage (preserving `5 ms` close), `4`-bank fuse ratings, and PCB trace widths | **YES** (Blocks 63-ch driver IC/MOSFET, TVS/Zener, fuses, PCB copper weight) |
| **`HW-11`** | **Maximum simultaneous active ejectors and duty cycle** | **PENDING** *(RTL supports up to all `63` simultaneously; typical industrial duty unknown)* | [ejector_thermal_analysis.md](../hardware/ejector_driver/ejector_thermal_analysis.md), [phase3_6_engineering_report.md](phase3_6_engineering_report.md) | Maximum simultaneous firing count $N_{sim}$ (`e.g., 10 vs. 20 vs. 63`), peak defective grain defect rate / duty cycle $D$, and adjacent-channel thermal clustering | Sets continuous vs. pulsed manifold current ($N_{sim} \times I_{coil}$), bank bulk capacitance $C_{bulk}$, smart-driver 8-ch die thermal limit, and chassis cooling | **YES** (Blocks bank fuses, bulk capacitors, smart-driver vs. discrete thermal signoff) |
| **`HW-12`** | **Main power supply voltage and surge capacity** | **PENDING** | [rear_power_architecture.md](../hardware/power_supply/rear_power_architecture.md), [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md) | Primary AC/DC machine bus (`110/230 VAC`, `24 VDC`, `12 VDC`), bulk solenoid PSU continuous/surge wattage, and camera supply rail/wattage | Sizes main bulk PSU, DC/DC pre-regulators for `P1..P7`, hardware E-stop contactor current rating, and holdup capacitance during `63`-valve bursts | **YES** (Blocks PSU selection, regulator ICs, E-stop contactor rating) |

---

## 3. Reconciliation With Earlier Phase 3.2 `hardware_specification_register.md`

During Phases 3.2–3.6, `HW-01`..`HW-12` underwent minor refinement before Phase 3.7 consolidated speed grade and ejector peak-load sizing cleanly:

| Phase 3.7 ID | Phase 3.7 Parameter | Earlier Phase 3.2 ID ([hardware_specification_register.md](hardware_specification_register.md)) | Notes |
|---|---|---|---|
| **`HW-01`** | FPGA part number & package | `HW-01` (part/pkg/speed) + `HW-02` (board vs. carrier) | Carrier/SoM vs. custom PCB decision remains tracked under `HW-01` |
| **`HW-02`** | FPGA speed grade | `HW-01` (split out cleanly) | Isolated speed/temp grade (`-1`/`-2`, `C`/`I`) |
| **`HW-03` – `HW-09`** | `VCCO`, Camera, RS-485, Cable | `HW-03` – `HW-09` (identical mapping) | Exact 1:1 correspondence across Phases 3.2 – 3.7 |
| **`HW-10`** | Solenoid coil voltage & current | `HW-10` + `HW-11` (topology/isolation) | Driver topology & isolation preference tracked alongside `HW-10` |
| **`HW-11`** | Max simultaneous active ejectors & duty cycle | *(Added from Phase 3.6 `phase3_6_engineering_report.md`)* | Essential thermal & bulk PSU sizing input |
| **`HW-12`** | Main power supply voltage & surge capacity | `HW-12` (identical mapping) | Governs `P1..P7` and bulk PSU |

---

## 4. Specification Dependency Diagram (Editable Mermaid)

```mermaid
flowchart LR
    HW01["HW-01: FPGA Part & Pkg<br/>(+ COTS vs Custom PCB)"] --> XDC["Vivado Project & Pinout .xdc"]
    HW02["HW-02: Speed Grade"] --> XDC
    HW03["HW-03: VCCO Bank Voltages"] --> XDC
    HW03 --> LVL["Level Shifters & PUDC_B"]

    HW04["HW-04: Camera Model & IF"] --> CAMFE["Front & Rear Camera Front-End"]
    HW05["HW-05: Pixel Depth & Color"] --> CAMFE
    HW06["HW-06: Taps & Pixel Clock"] --> CAMFE
    HW07["HW-07: EXSYNC Level"] --> CAMFE
    CAMFE --> HW03

    HW08["HW-08: RS-485 & Isolation"] --> RS485["5m Pair 1 & Pair 2 Transceivers"]
    HW09["HW-09: Cable Z0, Conn & Shield"] --> RS485
    RS485 --> HW03

    HW10["HW-10: Solenoid V & I<br/>(+ Driver Isolation)"] --> EJECT["63-Ch Ejector Stage & Flyback"]
    HW11["HW-11: Max Sim Ejectors & Duty"] --> EJECT
    EJECT --> HW12["HW-12: Main PSU & Surge Rating"]
    RS485 --> HW12
    CAMFE --> HW12
    HW01 --> HW12
```
