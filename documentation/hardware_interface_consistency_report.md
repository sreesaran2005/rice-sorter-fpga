# Hardware Interface Consistency Report (Phase 3.7)

**Project:** Rice Sorting Machine FPGA System (All 14 RTL Modules Audited)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **RTL INTERFACE AUDIT COMPLETE — NO RTL FILES MODIFIED**

---

## 1. Complete 14-Module RTL Inventory & Physical Role Classification

Every `.v` file under `rtl/` was inspected directly without modifying existing source files:

| # | Module | Source File | Role & Hardware Synthesis Mapping | Interface Notes / Findings |
|---|---|---|---|---|
| 1 | `front_node_top` | [front_node_top.v](../rtl/front/front_node_top.v) | **Front FPGA Physical Top** (`216` raw port bits) | Exposes `112`-bit `ext_*` bypass bus (unused when `USE_PIXEL_BINNER=1`) and `48`-bit counters; leaves `data_rs485_re_n_int` & `cam_timeout_cnt` internal/unconnected |
| 2 | `rear_node_top` | [rear_node_top.v](../rtl/rear/rear_node_top.v) | **Rear FPGA Physical Top** (`372` raw port bits) | Exposes `112`-bit `ext_*`, `64`-bit `merged_defect_lat/valid`, `48`-bit `rx_*_cnt`, `39`-bit config buses; leaves `data_rs485_re_n_int`, `slave_ready`, `line_mismatch_cnt`, `merged_exp_out`, `total_fire_count`, `front/rear_miss_cnt` internal |
| 3 | `rice_sorter_top` | [rice_sorter_top.v](../rtl/top/rice_sorter_top.v) | **Simulation-Only Dual-FPGA Harness** | Connects Front + Rear nodes via tri-state/fault-injection wires (`inj_break_sync_link`, `inj_break_data_link`, `inj_corrupt_data_bit`). **NEVER synthesize as single-FPGA top** (`scripts/create_front_project.tcl` / `create_rear_project.tcl` correctly exclude it) |
| 4 | `front_camera_master` | [front_camera_master.v](../rtl/front/front_camera_master.v) | Front line FSM, timeout (`37.5 µs` data / `10 µs` ACK), `link_fault` (`8` err) | `tx_busy` & `cam_timeout_cnt` unconnected in `front_node_top` (no functional loss) |
| 5 | `rear_camera_slave` | [rear_camera_slave.v](../rtl/rear/rear_camera_slave.v) | Rear line FSM, `250 ns` turnaround, `45 µs` timeout, ACK/NACK gen | `slave_ready` & `line_mismatch_cnt` unused at `rear_node_top` (good candidates for optional ILA/SPI telemetry) |
| 6 | `pixel_binner_63ch` | [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v) | `4096`-px `4-tap` binner (`1024` beats = `25.6 µs`, `65/66` px/ch) | Assumes `4` parallel `8-bit` pixels synchronous to `clk_40m`; needs front-end CDC/deserializer wrapper if `HW-04`/`HW-06` differs |
| 7 | `sync_controller` | [sync_controller.v](../rtl/common/sync_controller.v) | Master (`IS_MASTER=1`) / Slave (`IS_MASTER=0`) `56 µs` sync + `64 µs` watchdog | Slave leaves `sync_tx_out`/`sync_tx_de` unused; Master leaves `sync_rx_in`/`sync_lost_err` unused |
| 8 | `rs485_tx` | [rs485_tx.v](../rtl/common/rs485_tx.v) | Packet framing (`0xFE` + header + CRC16) + `100 ns` `DE` lead/hold | `rs485_de` maps directly to external `data_rs485_dir` (`DE` tied to `/RE`) |
| 9 | `rs485_rx` | [rs485_rx.v](../rtl/common/rs485_rx.v) | Dynamic `80..128b` body + CRC16 check + `20 µs` frame timeout | Exposes `rs485_re_n` (`~rx_en`), intentionally left open in both tops because external `/RE` tracks `DE` via `data_rs485_dir` |
| 10 | `manchester_enc` | [manchester_enc.v](../rtl/common/manchester_enc.v) | `10 Mbps` IEEE 802.3 Manchester encoder (`50 ns` half-bit) | Idle output HIGH (`MARK`), matching external fail-safe RS-485 biasing |
| 11 | `manchester_dec` | [manchester_dec.v](../rtl/common/manchester_dec.v) | `2-FF` sync + `0xFE` SFD lock + `[3..5]` mid-bit decoder | Requires external total skew `< ±20 ns` across `5 m` cable + transceivers/isolators |
| 12 | `crc16_ccitt` | [crc16_ccitt.v](../rtl/common/crc16_ccitt.v) | Bit-serial CRC-16-CCITT (`0x1021`, init `0xFFFF`) | Combinational `crc_ok = (crc_out == 16'h0000)` |
| 13 | `data_buffer_63b` | [data_buffer_63b.v](../rtl/rear/data_buffer_63b.v) | Double-buffered Front/Rear `63b` merge + missing-Front fallback | `merged_exp_out`, `front_present_lat`, `rear_present_lat`, `front_miss_cnt`, `rear_miss_cnt` unused at `rear_node_top` |
| 14 | `ejector_control` | [ejector_control.v](../rtl/rear/ejector_control.v) | `512 × 63` flight delay + `63` `7 ms`/`5.04 ms` valve FSMs + `STOP` drain | Synthesizes `delay_line` as `32,256 FDRE` FFs + `11k LUT6` (`RAM` refactor optional in Phase 3.8+ if `<XC7S50` device desired); `total_fire_count` internal only |

---

## 2. Port-by-Port Physical Classification (`front_node_top` & `rear_node_top`)

### A. `front_node_top` (`216` Raw Bits $\rightarrow$ `42–51` Physical Pins Required)

| Signal Group | Exact RTL Port(s) | Bit Width | Classification | Physical Board Handling |
|---|---|---|---|---|
| **Mandatory Core & Sync** | `clk_40m`, `rst_n` | `2` | **Required Physical Pin** | `40 MHz` XO (`MRCC/SRCC`), POR voltage supervisor + pushbutton |
| **Mandatory RS-485** | `sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd` | `4` | **Required Physical Pin** | `3.3V` LVCMOS to Pair 1 TX & Pair 2 half-duplex PHY (`10 kΩ` pull-up on `RO`) |
| **Mandatory Camera IF** | `pix_valid`, `pix_data_4tap[31:0]`, `cam_line_trig` | `34` | **Required Physical Pin** *(width depends on `HW-04..HW-07`)* | Parallel `4-tap` bus, Channel Link deserializer output, or replaced by `LVDS` pairs + `ISERDESE2` |
| **Run Control & Status** | `run_enable`, `ack_enable`, `test_mode`, `sync_running`, `link_ok`, `link_fault` | `6` | **Physical Pin / DIP / LED** | Front-panel DIPs/PLC enables + status LEDs (or SPI/UART control) |
| **Static Config Buses** | `exp_cnt_cfg[1:0]`, `defect_thresh[7:0]` | `10` | **Move to Wrapper Reg Bank** | Default constants in wrapper + runtime update over 4-wire SPI/UART |
| **Unused Bypass Bus** | `ext_data_valid`, `ext_defect_63b[62:0]`, `ext_exp_data[47:0]` | `112` | **Unused when `USE_PIXEL_BINNER=1`** | Tie `0` inside physical top wrapper (unless `HW-04` is smart pre-binned camera) |
| **Telemetry Counters** | `tx_frame_cnt[15:0]`, `ack_ok_cnt[15:0]`, `ack_err_cnt[15:0]` | `48` | **Internal Debug / Telemetry** | Expose via Vivado ILA / JTAG or 4-pin SPI/UART status registers |

### B. `rear_node_top` (`372` Raw Bits $\rightarrow$ `107–111` Physical Pins Required)

| Signal Group | Exact RTL Port(s) | Bit Width | Classification | Physical Board Handling |
|---|---|---|---|---|
| **Mandatory Core & Reset** | `clk_40m`, `rst_n` | `2` | **Required Physical Pin** | `40 MHz` XO (`MRCC/SRCC`), POR voltage supervisor |
| **Mandatory RS-485** | `sync_rs485_rxd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd` | `4` | **Required Physical Pin** | `3.3V` LVCMOS to Pair 1 RX (`/RE=GND`) & Pair 2 half-duplex PHY (`10 kΩ` pull-up on `RO`) |
| **Mandatory Camera IF** | `pix_valid`, `pix_data_4tap[31:0]`, `cam_line_trig` | `34` | **Required Physical Pin** *(pending `HW-04..HW-07`)* | Synchronized to Rear camera front-end |
| **Mandatory 63 Ejectors** | `ejector_out[62:0]` | **`63`** | **Required Physical Pins** | Split across `2` HR banks (`32 + 31`); `10 kΩ` external pull-downs + `PUDC_B = VCCO_0` |
| **Mandatory Safety & Status** | `force_ejector_off`, `sync_running`, `sync_lost_err`, `comm_ok` | `4` | **Required Physical Pin** | E-stop interlock input (active-HIGH disables ejectors) + `3` LEDs / PLC alarms |
| **Calibration / Config** | `merge_mode[1:0]`, `failsafe_front_zero`, `defect_thresh[7:0]`, `flight_delay_lines[8:0]`, `pulse_on_lines[9:0]`, `close_guard_lines[9:0]` | `40` | **Move to Wrapper Reg Bank** | Default parameterized constants + runtime HMI/PLC tuning via 4-pin SPI/UART |
| **Unused Bypass Bus** | `ext_data_valid`, `ext_defect_63b[62:0]`, `ext_exp_data[47:0]` | `112` | **Unused when `USE_PIXEL_BINNER=1`** | Tie `0` inside physical top wrapper |
| **Debug / Telemetry Outputs** | `ejector_update_pulse`, `merged_defect_lat[62:0]`, `merged_valid`, `rx_ok_cnt[15:0]`, `rx_err_cnt[15:0]`, `rx_timeout_cnt[15:0]` | `113` | **Internal Debug / Telemetry** | Expose via Vivado ILA or internal SPI/UART telemetry registers (**NEVER route 113 pins out**) |

---

## 3. Simulation-Only Signals & Behavioral Gaps vs. Physical Hardware

1. **Dual-FPGA Simulation Harness (`rice_sorter_top.v`):**
   * Exposes separate `front_clk_40m` and `rear_clk_40m`, plus three fault-injection inputs: `inj_break_sync_link`, `inj_break_data_link`, and `inj_corrupt_data_bit`.
   * Contains a continuous behavioral RS-485 bus mux (`bus_line`) that must **never** be synthesized into a physical FPGA bitstream.
2. **Physical Signals Needed on Real PCB That Are NOT Explicit Ports in Core RTL Today:**
   * **`hw_drv_en` (Rear Hardware Driver Enable):** Hardware interlock gating solenoid driver supply / opto bias via `~rst_n || force_ejector_off || sync_lost_err`.
   * **Camera Asynchronous Interface (`pclk` + `CDC FIFO` + `MMCM`):** Needed only if `HW-06`/`HW-07` confirms camera pixel clock is not already phase-locked/synchronous to `clk_40m`.
   * **External `SPI` / `UART` / `AXI-Lite` Configuration & Telemetry Slave (`4` pins):** Required in a physical board wrapper to configure `flight_delay_lines[8:0]`, `pulse_on_lines[9:0]`, `close_guard_lines[9:0]`, `defect_thresh[7:0]`, `merge_mode[1:0]`, and read `rx_*_cnt` / `ack_*_cnt` without allocating `~150` wasted package pins.
   * **FPGA Dedicated Configuration Pins (`Bank 0` / `Bank 14`):** `JTAG` (`TCK`, `TMS`, `TDI`, `TDO`), `QSPI` (`CCLK`, `FCS_B`, `DQ[3:0]`), `PROGRAM_B`, `INIT_B`, `DONE`, `CFGBVS`, and `PUDC_B`.

---

## 4. Board-Level Physical Wrapper Architecture (Editable Mermaid)

```mermaid
flowchart LR
    subgraph REAR_WRAPPER["Proposed Phase 3.8+ Board Wrapper: rear_board_top (No Core RTL Edits Needed)"]
        direction LR
        HOST_IF["External HMI / MCU<br/>(4-pin SPI / UART)"] --> REGBANK["Config & Telemetry<br/>Register Bank<br/>(flight_delay, pulse_on,<br/>close_guard, thresh, merge,<br/>rx_*_cnt, miss_cnt)"]
        CAM_FE["Physical Camera Front-End<br/>(Channel Link / ISERDESE2 / CDC)<br/>(PENDING HW-04..HW-07)"] --> CORE
        REGBANK -->|"40-bit Config"| CORE["Untouched RTL Core:<br/>rear_node_top<br/>(372 raw ports internalized)"]
        CORE -->|"113-bit Debug"| REGBANK
        CORE -->|"4 RS-485"| PHY485["Pair 1 & Pair 2<br/>RS-485 Transceivers"]
        CORE -->|"63 Ejectors + Safety"| DRV["63-Ch Driver Stage<br/>(10 kΩ Pull-Downs + HW_DRV_EN)<br/>(PENDING HW-10, HW-11)"]
    end
```
