# PHASE 3.7 Report: Hardware Specification Closure & Xilinx FPGA Feasibility

**Project:** Rice Sorting Machine Dual-FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) + Vivado Simulator (`xsim v2025.1.0`) ONLY  
**Date:** 2026-12-02  
**Status:** **PHASE 3.7 COMPLETE — AWAITING USER SPECIFICATION SIGN-OFF BEFORE PHASE 3.8**

---

## 1. Executive Summary

Phase 3.7 consolidated every hardware specification from Phases 3.1 – 3.6 into a single master register, executed live Xilinx Vivado `2025.1` part-database and Out-of-Context (OOC) synthesis feasibility checks for `front_node_top` and `rear_node_top`, audited all `14` untouched RTL files for physical pinout consistency, and built the hardware decision matrix.

### Verified Technical Facts Established in Phase 3.7

1. **Zero RTL Regression & Complete Tool Compliance:** All `14` RTL modules under `rtl/` remain untouched; all `10` Vivado `xsim` testbenches previously verified passing (`Exit Code 0`, [phase3_2_sim_run.log](../reports/phase3_2_sim_run.log)).
2. **Vivado 2025.1 Measured Utilization (`xc7a50tfgg484-1` OOC Benchmark, `0` Errors / `0` Critical Warnings):**
   * `front_node_top`: **`813` Slice LUTs** (`2.49%`), **`777` Flip-Flops** (`1.19%`), `0` BRAMs, `0` DSPs ([phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)).
   * `rear_node_top`: **`12,701` Slice LUTs** (`38.96%`), **`34,605` Flip-Flops** (`53.08%`, including `32,256 FDRE` for `ejector_control`'s `512×63` `delay_line`), `4,284` F7 Muxes, `2,016` F8 Muxes, `0` BRAMs.
3. **Critical FPGA Selection Constraint (`XC7S25` Disqualified Unmodified):** Because unmodified `rear_node_top` uses **`34,605` FFs**, **Spartan-7 `xc7s25csga324-1` (`29,200` FFs) cannot fit unmodified Rear RTL**. Minimum feasible unmodified Xilinx families are **`XC7S50` (`CSGA324` / `FGGA484`), `XC7A35T` (`FGG484`, `83%` FF tight), `XC7A50T` (`FGG484`), or `XC7A100T` (`FGG484`)** — all featuring 100% `BT_HIGH_RANGE` (`1.2V–3.3V`) I/O banks.
4. **Physical Pinout Optimization Required (`rear_node_top` Board Wrapper):** Raw `rear_node_top` exposes `372` port bits (`190` in + `182` out), exceeding `210–250`-pin packages if wired straight to pins. A Phase 3.8 board-level wrapper (`rear_board_top`, without altering `rear_node_top.v`) internalizing `ext_*` (`112` bits), config buses (`40` bits), and debug telemetry (`113` bits) behind a `4`-pin SPI/UART register bank + Vivado ILA reduces physical FPGA user I/Os to **`107–112` pins** (Front reduces from `216` raw bits to **`46–51` pins**).
5. **Dual-Pair 10 Mbps RS-485 Hardware Envelope Locked:** Both `SYNC_DIFF` (`1` pin/node) and `DATA_DIFF` (`3` pins/node) meet `56 µs` timing at `40 MHz` (`16.75 µs` round-trip for `≤ 39 µs` camera capture), provided external `20–50 Mbps` transceivers/isolators stay `< ±20 ns` total edge skew and `t_DZ ≤ 70–100 ns` disable time.

---

## 2. Phase 3.7 Deliverables Index

| Deliverable | Path | Purpose |
|---|---|---|
| **Master Spec Register** | [master_hardware_specification_register.md](master_hardware_specification_register.md) | Consolidated `HW-01`..`HW-12` specifications, baseline constants, and blocking map |
| **FPGA Feasibility Report** | [fpga_device_feasibility_report.md](fpga_device_feasibility_report.md) | Vivado 2025.1 OOC metrics, 7-device pin/bank/FF feasibility table, multi-bank partition |
| **Interface Consistency Report** | [hardware_interface_consistency_report.md](hardware_interface_consistency_report.md) | Complete 14-module port classification (`physical` vs. `wrapper register` vs. `sim-only`) |
| **Hardware Selection Matrix** | [hardware_selection_matrix.md](hardware_selection_matrix.md) | Side-by-side option tables across all 7 hardware decision domains |
| **Vivado Feasibility Log** | [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log) | Live Vivado 2025.1 batch log (`get_parts`, `get_iobanks`, OOC `front_node_top` & `rear_node_top`) |
| **Phase 3.7 Summary** | [phase3_7_report.md](phase3_7_report.md) | This executive closure report and user decision questionnaire |

---

## 3. Explicit List of User Decisions Required to Unblock Phase 3.8+

Please confirm the following **`12` decisions** before Phase 3.8 (board wrappers, final `.xdc` pinouts, schematics, and BOM):

1. **`HW-01` (FPGA Part, Package & Carrier Type):** Do you want a custom Front/Rear carrier PCB or a specific COTS FPGA dev board / SoM? Which Xilinx part/package is approved (recommended baseline candidates: `XC7S50-CSGA324`/`FGGA484` or `XC7A50T-FGG484`, used identically on Front and Rear vs. split parts)? Should `delay_line` stay unmodified in FFs (`XC7S50`+ required) or move to BRAM later?
2. **`HW-02` (Speed & Temperature Grade):** Confirm `-1` vs. `-2` speed grade and Commercial (`C`, `0–85 °C`) vs. Industrial (`I`, `-40–100 °C`) grade.
3. **`HW-03` (`VCCO` Bank Voltages):** Confirm `3.3V` for RS-485/Ejector/Config HR banks, and specify required camera I/O bank voltage (`3.3V` vs. `2.5V` `LVDS_25` vs. `1.8V` Sub-LVDS).
4. **`HW-04` (Camera Make/Model & Physical Link):** Provide the exact `4096`-px line-scan camera model and interface (`Camera Link` Base/Medium MDR26, direct `LVDS`/`Sub-LVDS`, Parallel CMOS, CoaXPress, or GigE).
5. **`HW-05` (Pixel Depth & Color):** Confirm `8-bit` monochrome (`PIX_BITS=8`) vs. `10/12-bit` mono or `RGB`/`NIR` color channels.
6. **`HW-06` (Tap Count & Pixel Clock):** Confirm `4-tap @ 40 MHz` (`25.6 µs`) vs. `2-tap`/`8-tap` or higher-frequency pixel clock, and whether `pclk` is synchronous to FPGA `40 MHz` or requires an async CDC FIFO.
7. **`HW-07` (Camera Trigger `EXSYNC`):** Confirm camera trigger electrical level (`3.3V` CMOS, `5V` TTL, `RS-422` differential, `24V` opto, or `CC1` Camera Link) and minimum trigger pulse width.
8. **`HW-08` (RS-485 Isolation):** Confirm whether the `5 m` link requires **galvanic isolation** (`2.5–5 kVrms` isolated transceiver + isolated DC-DC) or unified star-ground non-isolated `3.3V` RS-485 (`20–50 Mbps` target).
9. **`HW-09` (5 m Cable & Shielding):** Specify exact cable (`100 Ω` Cat5e/6 SF/UTP vs. `120 Ω` industrial RS-485), connector (`RJ45` / `M12` / `DB9` / terminal block), and shield termination (`direct chassis` vs. `RC AC-bond`).
10. **`HW-10` (Solenoid Coils & Driver Topology):** Provide valve datasheet (`V_SOL = 12/24 VDC`, `R_coil`, steady/peak `I_coil`, `L_coil`, peak-and-hold need) and choose ejector driver topology/isolation (`Opto-Isolated MOSFET` vs. `Smart Multi-Channel Driver IC` vs. `Direct Low-Side MOSFET`).
11. **`HW-11` (Max Simultaneous Ejectors & Duty Cycle):** Specify worst-case simultaneous firing count ($N_{sim}$ out of `63`) and worst-case continuous valve duty cycle ($D$) for thermal & bank fuse sizing.
12. **`HW-12` (Main Power Supply Rails):** Confirm primary machine power input (`24 VDC`, `12 VDC`, `110/230 VAC` PSU), camera supply voltage/wattage, and bulk solenoid PSU capacity.

---

**Phase Gate:** Stopping at end of **Phase 3.7** as instructed. Do not modify RTL or assign package pins until user confirmation of `HW-01` – `HW-12` is received.
