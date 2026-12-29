# Rear FPGA Preliminary I/O Signal Allocation (`rear_node_top`)

**Status:** **PROVISIONAL — NO PACKAGE PINS OR FINAL IOSTANDARD ASSIGNED**  
**Rule Compliance:** Reflects exact ports of [`rear_node_top.v`](../../rtl/rear/rear_node_top.v). Physical pin assignment is blocked until `HW-01` (exact Xilinx part/package) and `HW-03` (`VCCO`) are confirmed.

---

## 1. Core Hardware & External Interface Signals (Physical FPGA Pins Required)

| Signal Name | Dir | Width | Function | RTL Port (`rear_node_top`) | Voltage Req. | I/O Bank Req. | Status |
|---|---|---|---|---|---|---|---|
| `clk_40m` | IN | `1` | `40 MHz` (`25 ns`) system clock from XO | `clk_40m` | `PENDING` (`HW-03`) | Dedicated MRCC/SRCC clock pin | **PENDING** |
| `rst_n` | IN | `1` | Active-LOW power-on / manual reset | `rst_n` | `PENDING` (`HW-03`) | Standard HR/HD GPIO (`3.3V` pref) | **PENDING** |
| `sync_rs485_rxd` | IN | `1` | Pair 1 `SYNC_DIFF` receiver (`RO`) | `sync_rs485_rxd` | `3.3V` (or level-shift) | HR Bank (`3.3V` pref) | **PENDING** (`HW-03`/`HW-08`) |
| `data_rs485_txd` | OUT | `1` | Pair 2 `DATA_DIFF` TX data (`DI`) | `data_rs485_txd` | `3.3V` (or level-shift) | HR Bank (`3.3V` pref) | **PENDING** (`HW-03`/`HW-08`) |
| `data_rs485_dir` | OUT | `1` | Pair 2 half-duplex direction (`DE=/RE`) | `data_rs485_dir` | `3.3V` (or level-shift) | HR Bank (`3.3V` pref) | **PENDING** (`HW-03`/`HW-08`) |
| `data_rs485_rxd` | IN | `1` | Pair 2 `DATA_DIFF` RX data (`RO`) | `data_rs485_rxd` | `3.3V` (or level-shift) | HR Bank (`3.3V` pref) | **PENDING** (`HW-03`/`HW-08`) |
| `pix_data_4tap` | IN | `32` | `4-tap × 8-bit` camera pixel input (`USE_PIXEL_BINNER=1`) | `pix_data_4tap[31:0]` | `PENDING` (`HW-04`) | Camera I/O Bank (`HW-03`) | **PENDING** |
| `pix_valid` | IN | `1` | Valid strobe for `4` pixels/clk (`LVAL`) | `pix_valid` | `PENDING` (`HW-04`) | Camera I/O Bank (`HW-03`) | **PENDING** |
| `cam_line_trig` | OUT | `1` | Rear line-scan `EXSYNC` trigger (`25 ns` pulse) | `cam_line_trig` | `PENDING` (`HW-07`) | Camera I/O Bank (`HW-03`) | **PENDING** |
| `ejector_out` | OUT | `63` | `63` simultaneous solenoid channel outputs | `ejector_out[62:0]` | `3.3V` (or driver/opto IF) | Contiguous HR Bank(s), `63` pins | **PENDING** (`HW-01`, `HW-11`) |
| `force_ejector_off` | IN | `1` | Hardware E-stop / fault disable input | `force_ejector_off` | `PENDING` (`HW-03`) | Standard HR GPIO (pull-up/E-stop) | **PENDING** |
| `sync_running` | OUT | `1` | Status LED: Slave synced & running | `sync_running` | `PENDING` (`HW-03`) | Status LED Bank | **PENDING** |
| `sync_lost_err` | OUT | `1` | Fault LED / PLC alarm: `64 µs` sync lost | `sync_lost_err` | `PENDING` (`HW-03`) | Status LED Bank | **PENDING** |
| `comm_ok` | OUT | `1` | Status LED: Front-to-Rear CRC/LineID OK | `comm_ok` | `PENDING` (`HW-03`) | Status LED Bank | **PENDING** |

**Minimum Physical Signal Pin Subtotal:** `2` (clk/rst) + `4` (RS-485) + `34` (4-tap camera) + `63` (ejectors) + `4` (E-stop + 3 LEDs) = **`107` physical I/O pins** *(plus JTAG `4` + QSPI `6` dedicated config pins)*.

---

## 2. Internal Register / Wrapper Candidates (Currently Exposed on `rear_node_top`)

Per Phase 3.4 Task 7, the ports below exist in `rear_node_top.v` and should be bound to an internal register bank (SPI/UART/AXI or constant defaults + Vivado ILA) rather than consuming `150+` physical package pins:

| Signal Name | Dir | Width | Function | RTL Port (`rear_node_top`) | Recommended Physical Mapping | Status |
|---|---|---|---|---|---|---|
| `merge_mode` | IN | `2` | `00:OR`, `01:AND`, `10:FRONT`, `11:REAR` | `merge_mode[1:0]` | `2` DIP switches or internal config reg | **PENDING** |
| `failsafe_front_zero` | IN | `1` | Missing-Front fallback (`0`=use Rear, `1`=zero) | `failsafe_front_zero` | `1` DIP switch or internal config reg | **PENDING** |
| `defect_thresh` | IN | `8` | `8-bit` pixel defect threshold | `defect_thresh[7:0]` | Internal config reg (SPI/UART) | **PENDING** |
| `flight_delay_lines` | IN | `9` | Camera-to-nozzle flight delay (`0..511` lines) | `flight_delay_lines[8:0]` | Internal config reg (calibrated) | **PENDING** |
| `pulse_on_lines` | IN | `10` | Valve ON duration (`0` $\rightarrow$ `125` lines = `7.00 ms`) | `pulse_on_lines[9:0]` | Internal config reg | **PENDING** |
| `close_guard_lines` | IN | `10` | Valve close guard (`0` $\rightarrow$ `90` lines = `5.04 ms`) | `close_guard_lines[9:0]` | Internal config reg | **PENDING** |
| `ext_data_valid` / `ext_defect_63b` / `ext_exp_data` | IN | `112` | Direct bypass bus (unused if `USE_PIXEL_BINNER=1`) | `ext_*` | Tie `0` in board wrapper when `USE_PIXEL_BINNER=1` | **PENDING** (`HW-04`) |
| `ejector_update_pulse` | OUT | `1` | `1`-clk strobe on each `56 µs` ejector update | `ejector_update_pulse` | Internal / Vivado ILA / test header | **PROVISIONAL** |
| `merged_defect_lat` / `merged_valid` | OUT | `64` | Latched merged `63-bit` vector + strobe | `merged_defect_lat[62:0]`, `merged_valid` | Internal / Vivado ILA (do not pin out 63 extra pins) | **PROVISIONAL** |
| `rx_ok_cnt` / `rx_err_cnt` / `rx_timeout_cnt` | OUT | `48` | `3 × 16-bit` link diagnostic counters | `rx_*_cnt[15:0]` | Internal telemetry reg (SPI/UART/ILA) | **PROVISIONAL** |
