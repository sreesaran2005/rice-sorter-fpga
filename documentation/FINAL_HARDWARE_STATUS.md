# Final Hardware Status & Open Specifications (`HW-01` – `HW-12`)

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Date:** 2026-12-04  
**Status:** **RTL & OOC SYNTHESIS COMPLETE — PHYSICAL HARDWARE SPECIFICATIONS `PENDING`**

> **Academic Submission Transparency Statement:** No FPGA package pins (`PACKAGE_PIN`), no unconfirmed `IOSTANDARD`s, no fabricated vendor BOM part numbers, and no physical hardware bench measurements are claimed in this repository. Every unconfirmed external parameter remains strictly labeled **`PENDING`**.

---

## 1. Confirmed System & RTL Specifications

| Parameter | Confirmed Specification | Source Module / Verification |
|---|---|---|
| **Architecture** | Dual Xilinx FPGA nodes: Front (`front_node_top`, Master) + Rear (`rear_node_top`, Slave + Ejectors) | [front_node_top.v](../rtl/front/front_node_top.v), [rear_node_top.v](../rtl/rear/rear_node_top.v) |
| **System Clock** | `40.000 MHz` (`25.000 ns` period; `clk_40m`) | `LINE_PERIOD_CLKS = 2240` |
| **Scan Line Rate** | `56.000 µs` (`2,240` clks); `line_end_pulse` at `55.6 µs` (`2224` clks) | [sync_controller.v](../rtl/common/sync_controller.v) |
| **Line Resolution** | `4,096` pixels per line (`Ch 0..61`: `65` px; `Ch 62`: `66` px) | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v) |
| **Ejector Array** | `63` parallel pneumatic channels (`~4.2 mm` nozzle spacing) | [ejector_control.v](../rtl/rear/ejector_control.v) |
| **Flight Delay Range** | Programmable `0..511` lines (`0` to `28.616 ms`, `512 × 63` circular memory) | [ejector_control.v](../rtl/rear/ejector_control.v), [ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v) |
| **Valve Pulse Timing** | Default ON: `125` lines (`7.000 ms`, spec `≥ 6 ms`); Default OFF guard: `90` lines (`5.040 ms`, spec `≥ 5 ms`) | [ejector_control.v](../rtl/rear/ejector_control.v) |
| **Inter-Board Link** | `5 m` cable, `2` RS-485 differential pairs (`SYNC_DIFF` unidir, `DATA_DIFF` half-duplex) | [rs485_architecture.md](../hardware/communication/rs485_architecture.md) |
| **Encoding & CRC** | `10.000 Mbps` IEEE 802.3 Manchester (`HALF_BIT_CLKS = 2`) + `CRC-16-CCITT` (`0x1021`) + `8b` `LINE_ID` + ACK/NACK (`4'hA`/`4'h5`) | [manchester_enc.v](../rtl/common/manchester_enc.v), [crc16_ccitt.v](../rtl/common/crc16_ccitt.v) |
| **Fault & Safety Paths** | `64 µs` SYNC watchdog (`sync_lost_err`), autonomous `STOP`-drain (`56 µs` tick), `force_ejector_off` E-stop, `hw_drv_en` | [rear_node_top.v](../rtl/rear/rear_node_top.v), [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v) |

---

## 2. Provisional Architecture Specifications (Pending Hardware Sign-Off)

| Subsystem | Provisional Baseline Parameter | Why Provisional |
|---|---|---|
| **Camera Input Bus** | `4-tap × 8-bit` synchronous parallel pixel bus (`32b` + `pix_valid` = `1024` clks = `25.6 µs`) | Exact camera PHY (`Camera Link` / `LVDS` / `CMOS`) pending `HW-04..HW-07` |
| **Board SPI Interface** | `24`-bit Mode 0 (`SCK ≤ 2.0 MHz` max @ `40 MHz` `clk_40m`, `t_CS_hold ≥ 10 ns`, `t_CS_setup ≥ 15 ns`) | Physical `T_co` + isolator propagation closure pending `HW-01`/`HW-03` |
| **External Switch Debounce** | `SW_DEB_CLKS = 40000` (`1.000 ms` release debounce; `100 ns` E-stop assertion) | Tunable once mechanical switch/PLC relay bounce time is specified |
| **BRAM Optimization Candidate** | `ejector_control_bram_v2.v` (`1 × RAMB36E1`, `rst_n && decision_valid`, `valid_fill_cnt` stale guard) | Approved for controlled integration; original 14 RTL files preserved untouched |
| **FPGA Benchmark Device** | `xc7a50tfgg484-1` & `xc7s50csga324-1` queried in Vivado `2025.1` OOC feasibility | Used strictly as capacity/OOC benchmarks; no final board selected (`HW-01`) |

---

## 3. Pending Hardware Specifications Blocking Physical Build (`HW-01` – `HW-12`)

Consolidated from [master_hardware_specification_register.md](master_hardware_specification_register.md):

| ID | Category | Current Status | What Remains Pending Before PCB / Bitstream |
|---|---|---|---|
| **`HW-01`** | **FPGA Part, Package & Carrier Board** | **PENDING** | Confirm COTS dev board/SoM vs. custom Front/Rear PCBs and exact part (feasible options: `XC7S50`, `XC7A50T`, `XC7A100T`, `XC7A35T`; note `XC7S25` cannot fit unmodified FF Rear RTL). |
| **`HW-02`** | **FPGA Speed & Temp Grade** | **PENDING** | Confirm `-1` vs. `-2` and Commercial (`C`) vs. Industrial (`I`) temperature grade. |
| **`HW-03`** | **FPGA I/O Bank Voltages (`VCCO`)** | **PENDING** | Confirm `3.3V` HR banks for RS-485 & `63` ejectors, plus camera bank (`3.3V` / `2.5V` `LVDS_25` / `1.8V` Sub-LVDS). |
| **`HW-04`** | **Camera Make/Model & Link PHY** | **PENDING** | Exact `4096`-px camera model and electrical standard (`Camera Link` MDR26, `LVDS`, `CMOS`, `CoaXPress`). |
| **`HW-05`** | **Pixel Bit Depth & Color Channels** | **PENDING** | `8-bit` monochrome (`PIX_BITS=8` default) vs. `10/12-bit` or `RGB/NIR`. |
| **`HW-06`** | **Tap Count & Pixel Clock** | **PENDING** | Confirm `4-tap @ 40 MHz` vs. other tap counts (`1-tap @ 40 MHz` violates `56 µs`) and async `pclk` CDC FIFO requirement. |
| **`HW-07`** | **Camera Trigger (`EXSYNC`) Standard** | **PENDING** | Confirm electrical standard (`3.3V CMOS`, `5V TTL`, `RS-422`, `24V opto`, `CC1`) and minimum pulse width (`25 ns` default). |
| **`HW-08`** | **RS-485 Transceiver & Isolation** | **PENDING** | Specify isolated (`2.5–5 kVrms` + ISO DC-DC) vs. non-isolated `3.3V` `20–50 Mbps` RS-485 PHYs (`skew < 5 ns`, `t_DZ ≤ 70 ns`). |
| **`HW-09`** | **5 m Cable, Connector & Shielding** | **PENDING** | Specify cable impedance (`100 Ω` Cat5e/6 vs. `120 Ω` RS-485), connector (`RJ45`/`M12`/`DB9`), and chassis shield bond. |
| **`HW-10`** | **Solenoid Valve Voltage & Current** | **PENDING** | Coil datasheet (`12/24 VDC`, `R_coil`, peak/hold `I_coil`, `L_coil`) and driver topology (`Smart IC` vs. `Opto+MOSFET` vs. `Direct MOSFET`). |
| **`HW-11`** | **Max Simultaneous Valves & Duty Cycle** | **PENDING** | Worst-case $N_{sim}$ active nozzles out of `63` and continuous duty cycle $D$ for thermal/fuse sizing. |
| **`HW-12`** | **Main Power Supply & Surge Capacity** | **PENDING** | Machine input rail (`24 VDC` / `12 VDC` / `110–230 VAC`), camera rail, and bulk solenoid surge PSU wattage. |

---

## 4. Pending Physical Verification Milestones

1. **Final Pin Assignment (`.xdc`):** Assign physical `PACKAGE_PIN`, `IOSTANDARD`, `CFGBVS`, and `PUDC_B = VCCO_0` once `HW-01`–`HW-03` are selected (provisional templates currently have all `PACKAGE_PIN` lines commented out).
2. **Camera I/O Timing Constraints:** Replace `PENDING` placeholders on `33` camera inputs (`pix_data_4tap[*]`, `pix_valid`) and `1` output (`cam_line_trig`) with exact `set_input_delay` / `set_output_delay` values once `HW-04`–`HW-07` are confirmed.
3. **Full Vivado Place-and-Route (`opt_design`, `place_design`, `route_design`) & Physical Hardware Testing:** Generate final routed timing closure, oscilloscope `5 m` `10 Mbps` eye diagrams, `63`-channel solenoid load switching, and hardware E-stop contactor tests once PCB prototypes exist.
