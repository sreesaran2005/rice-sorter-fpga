# PHASE 3.4: Rear FPGA Hardware Architecture (Provisional)

**Subsystem:** Rear Line-Scan Camera Controller, Merger & 63-Channel Ejector Controller (Slave Node)  
**RTL Top Module:** [`rear_node_top`](../../rtl/rear/rear_node_top.v)  
**Tools:** Google Antigravity AI + Xilinx Vivado (`2025.1`) ONLY  
**Status:** **PROVISIONAL** — FPGA part (`HW-01`), board (`HW-02`), `VCCO` (`HW-03`), camera interface (`HW-04`..`HW-07`), RS-485 isolation (`HW-08`/`HW-09`), solenoid electrical specs (`HW-10`/`HW-11`), and power supply ratings (`HW-12`) remain **`PENDING`**.

---

## 1. Inspected RTL Interfaces & Verified Constants (`rear_node_top` Hierarchy)

Directly verified from the existing RTL files (no RTL modifications made):

| Module | Source File | Verified Parameters & Role |
|---|---|---|
| `rear_node_top` | [rear_node_top.v](../../rtl/rear/rear_node_top.v) | Top wrapper (`LINE_PERIOD_CLKS=2240`, `HALF_BIT_CLKS=2`, `USE_PIXEL_BINNER=1`, `DELAY_DEPTH=512`, `DEF_ON_LINES=125`, `DEF_OFF_LINES=90`). Wires `force_all_off = force_ejector_off || sync_lost_err`. |
| `sync_controller` (`IS_MASTER=0`) | [sync_controller.v](../../rtl/common/sync_controller.v) | Slave `SYNC_DIFF` receiver: `2-FF` sync + `4`-clk (`100 ns`) LOW glitch filter, `seen_stop_low` open-circuit guard, `STOP >= 32` clks (`800 ns`), `WATCHDOG_CLKS=2560` (`64 µs` $\rightarrow$ `sync_lost_err`), `line_end_pulse` at clk `2224` (`55.6 µs`). |
| `pixel_binner_63ch` | [pixel_binner_63ch.v](../../rtl/common/pixel_binner_63ch.v) | `4096`-px `4-tap @ 40 MHz` (`1024` clks = `25.6 µs`) divider-free binner (`65 px` for Ch `0..61`, `66 px` for Ch `62`). |
| `rear_camera_slave` | [rear_camera_slave.v](../../rtl/rear/rear_camera_slave.v) | 5-state FSM (`RC_STOP`, `RC_WAIT_LINE`, `RC_ACTIVE`, `RC_TURNAROUND`, `RC_SEND_ACK`); `TURNAROUND_CLKS=10` (`250 ns`), `RX_TIMEOUT_CLKS=1800` (`45 µs`), verifies `rx_line_id == cur_line_id`, sends `4'hA` ACK or `4'h5` NACK. |
| `rs485_rx` / `manchester_dec` / `crc16_ccitt` | [rs485_rx.v](../../rtl/common/rs485_rx.v), [manchester_dec.v](../../rtl/common/manchester_dec.v), [crc16_ccitt.v](../../rtl/common/crc16_ccitt.v) | `0xFE` SFD lock, `[3..5]` mid-bit window, `80..128b` dynamic body + `CRC-16-CCITT` (`0x1021`), `FRAME_TIMEOUT_CK=800` (`20 µs`). |
| `rs485_tx` / `manchester_enc` | [rs485_tx.v](../../rtl/common/rs485_tx.v), [manchester_enc.v](../../rtl/common/manchester_enc.v) | Reverse `40-bit` (`4.0 µs`) ACK/NACK serializer (`tx_is_ack=1`) with `100 ns` `DE` lead/hold guards. |
| `data_buffer_63b` | [data_buffer_63b.v](../../rtl/rear/data_buffer_63b.v) | Double-buffered staging (`stage_front_*`, `stage_rear_*`), `OR`/`AND`/`FRONT`/`REAR` merge, missing-Front fallback, single-clock simultaneous `merged_defect_out[62:0]` latch on `line_end_pulse`. |
| `ejector_control` | [ejector_control.v](../../rtl/rear/ejector_control.v) | `512 × 63` circular BRAM flight-delay (`0..28.6 ms`), `63` parallel channel FSMs (`V_IDLE`, `V_OPEN` default `125` lines = `7.00 ms` [$\ge 6\text{ ms}$], `V_CLOSE_GUARD` default `90` lines = `5.04 ms` [$\ge 5\text{ ms}$]), autonomous `56 µs` `STOP`-drain tick (`2256` clks), `force_all_off`. |

---

## 2. Detailed Rear FPGA Hardware Architecture (15 Subsystems)

1. **Rear Camera Input Interface (`HW-04`, `HW-05`: `PENDING`):** Supports `pix_data_4tap[31:0]` + `pix_valid` (provisional `4-tap × 8-bit` parallel or deserialized Channel Link / `ISERDESE2` front-end) when `USE_PIXEL_BINNER = 1`, or `ext_defect_63b[62:0]` + `ext_data_valid` bypass when `USE_PIXEL_BINNER = 0`.
2. **Camera Pixel Clock (`HW-06`, `HW-07`: `PENDING`):** Synchronous `40 MHz` (`clk_40m`) in provisional baseline (`4-tap = 160 MPix/s = 25.6 µs`); if the final camera outputs an asynchronous `pclk`, a dual-clock BRAM FIFO will bridge `pclk` into `clk_40m`.
3. **Camera Synchronization Signals (`HW-07`: `PENDING`):** `cam_line_trig` (`1`-cycle `25 ns` pulse triggered from Slave `line_start_pulse` after `~175 ns` cable + glitch-filter alignment) drives the Rear camera's `EXSYNC` via an external level/differential trigger driver.
4. **40 MHz FPGA Clock (`clk_40m`):** Dedicated `40.000 MHz` (`≤ ±50 ppm`) crystal oscillator (`XO`) into an MRCC/SRCC global clock pin $\rightarrow$ `BUFG`. Unused MMCM/PLL reserved for optional `80/160 MHz` expansion.
5. **Reset & Watchdog Circuits:** External POR voltage supervisor + manual/PLC reset (`rst_n`, active-LOW). Internal dual watchdog: (a) `64 µs` `SYNC` loss watchdog (`sync_lost_err`) immediately forcing `ejector_out = 0`, and (b) `45 µs` `RX` packet watchdog (`rx_timeout_cnt`).
6. **Front FPGA RS-485 Data Receiver:** Half-duplex RS-485 transceiver (`RO` $\rightarrow$ `data_rs485_rxd`, `DE=/RE=data_rs485_dir`), fail-safe biased (`idle = 1`), `100/120 Ω` terminated + TVS protected (`HW-08`/`HW-09`: `PENDING`).
7. **Front FPGA Synchronization Receiver:** Dedicated unidirectional RS-485 receiver on Pair 1 (`SYNC_DIFF`), `/RE` hard-tied to `GND` externally (`1` FPGA input pin `sync_rs485_rxd`), terminated & TVS protected.
8. **Rear FPGA ACK/NACK Transmitter:** After `250 ns` (`TURNAROUND_CLKS=10`) bus settle, `rear_camera_slave` drives `data_rs485_dir = 1` and transmits a `40-bit` (`4.0 µs`) Manchester ACK (`4'hA`) or NACK (`4'h5`) + echoed `LINE_ID` + `CRC-16`.
9. **CRC Verification Interface:** `crc16_ccitt` inside `rs485_rx` evaluates `0x1021` residual (`crc_ok = 1` iff `0x0000`) on the cycle immediately following the final CRC bit (`ST_CHECK_CRC`), gating `buf_front_we`.
10. **Front/Rear Defect Data Merger:** `data_buffer_63b` combines `stage_front_defect` and `stage_rear_defect` per `merge_mode` (`00`: `OR`, `01`: `AND`, `10`: `FRONT`, `11`: `REAR`). Missing Front packet falls back to Rear-only (`failsafe_front_zero=0`).
11. **63-Channel Data Buffer:** Staging registers capture Front (`~38 µs`) and Rear (`~25.6 µs`) asynchronously; on `line_end_pulse` (`55.6 µs`), `merged_defect_out[62:0]` updates simultaneously on a **single `40 MHz` clock edge**.
12. **Ejector Timing Controller:** `512 × 63` BRAM circular buffer aligns optical detection height to nozzle height (`flight_delay_lines`), followed by `63` parallel `V_OPEN` (`≥ 6 ms`) / `V_CLOSE_GUARD` (`≥ 5 ms`) FSMs with autonomous `56 µs` `STOP`-drain.
13. **63-Channel Output Interface:** `ejector_out[62:0]` (`63` simultaneous FPGA outputs) routed via safety pull-downs and isolation/gate-driver stage to the pneumatic manifold (`hardware/ejector_driver/ejector_driver_architecture.md`).
14. **Power Supply Architecture:** Isolated/separated domains for FPGA core/aux/I/O, RS-485 (`±` isolation `PENDING`), Rear camera, and bulk solenoid rails (`hardware/power_supply/rear_power_architecture.md`).
15. **FPGA Configuration Interface:** Master QSPI NOR Flash (`M[2:0]=3'b001`), 14-pin Xilinx JTAG header, `PROGRAM_B`/`INIT_B`/`DONE` supervision.

---

## 3. Communication Architecture Verification (`SYNC_DIFF` & `DATA_DIFF`)

| Link Parameter | Verified RTL Behavior | Hardware / Electrical Status |
|---|---|---|
| **Pair 1 (`SYNC_DIFF`)** | Unidirectional Front $\rightarrow$ Rear (`sync_rs485_rxd`, `1` pin; external `/RE=GND`). `4`-clk glitch filter + `64 µs` watchdog. | `100/120 Ω` termination, TVS ESD (`HW-08` isolation & `HW-09` shield `PENDING`) |
| **Pair 2 (`DATA_DIFF`)** | Half-duplex `10 Mbps` Manchester (`data_rs485_txd`, `data_rs485_rxd`, `data_rs485_dir` = merged `DE=/RE`, `3` pins). | `100/120 Ω` termination, fail-safe `A>B` biasing, TVS (`HW-08`/`HW-09` `PENDING`) |
| **Forward Data & CRC** | `8b 0xFE + 8b Ctrl + 8b LineID + 64b Defect + 0..48b Exp + 16b CRC16`; verified bit-exact inside `56 µs`. | Verified in `tb_rs485_link` & `tb_rice_sorter_top` |
| **Reverse ACK/NACK** | `40-bit` (`4.0 µs`) reply after `250 ns` turnaround; rejects `LINE_ID` mismatch & CRC failures. | Verified in `tb_rear_camera_slave` & `tb_rice_sorter_top` |

---

## 4. Editable Block Diagram Source (Mermaid)

```mermaid
flowchart TB
    subgraph LINK_IN["5m Dual-Pair RS-485 Link (Isolation PENDING HW-08, HW-09)"]
        RX_SYNC["RS-485 RX #1 (/RE=GND)<br/>Pair 1: SYNC_DIFF"]
        TXRX_DATA["RS-485 Half-Duplex #2 (DE=/RE=DIR)<br/>Pair 2: DATA_DIFF"]
    end

    subgraph CAM_REAR["Rear Camera Front-End (PENDING HW-04..07)"]
        SENS_R["Rear 4096-px Line-Scan Camera"] --> PHY_R["Camera IF / Level Shift"]
        TRIG_R["EXSYNC Driver"] --> SENS_R
    end

    subgraph FPGA_R["Rear Xilinx FPGA (rear_node_top @ 40 MHz)"]
        SYNC_S["sync_controller (IS_MASTER=0)<br/>2-FF + Glitch Filter + 64us WD"]
        BIN_R["pixel_binner_63ch<br/>4096px @ 4-tap = 25.6 us"]
        RX_D["rs485_rx + manchester_dec + crc16"]
        TX_A["rs485_tx + manchester_enc + crc16"]
        SLAVE["rear_camera_slave FSM<br/>LineID + CRC + 250ns TA + ACK"]
        BUF["data_buffer_63b<br/>Double-Buffer + Single-Clk Latch"]
        EJECT["ejector_control (63ch)<br/>512x63 BRAM + 6ms/5ms FSM + STOP Drain"]

        RX_SYNC -- "sync_rs485_rxd" --> SYNC_S
        TXRX_DATA -- "data_rs485_rxd" --> RX_D
        TX_A -- "data_rs485_txd / dir" --> TXRX_DATA
        SYNC_S --> SLAVE
        SLAVE -- "cam_line_trig" --> BIN_R & TRIG_R
        PHY_R -- "pix_data_4tap / pix_valid" --> BIN_R
        BIN_R --> SLAVE
        RX_D --> SLAVE --> TX_A
        SLAVE --> BUF
        SYNC_S -- "line_end_pulse (55.6us)" --> BUF
        BUF -- "merged_defect_out[62:0]" --> EJECT
        SYNC_S -- "sync_lost_err -> force_all_off" --> EJECT
    end

    subgraph DRV["63-Channel Ejector Driver Stage (PENDING HW-10, HW-11)"]
        PD["10k Pull-Downs + ESD / Isolation"] --> FET["63x MOSFET / Smart Driver + Flyback"]
    end

    EJECT -- "ejector_out[62:0] (Simultaneous)" --> PD
    FET --> VALVES["63 Pneumatic Solenoids (270 mm Chute)"]
```

---

## 5. Vivado Compatibility Audit (`rear_node_top` vs. Hardware)

### Actual `rear_node_top` Ports
* **Inputs (`79` bits total):** `clk_40m` (1), `rst_n` (1), `merge_mode[1:0]` (2), `failsafe_front_zero` (1), `force_ejector_off` (1), `defect_thresh[7:0]` (8), `flight_delay_lines[8:0]` (9), `pulse_on_lines[9:0]` (10), `close_guard_lines[9:0]` (10), `pix_valid` (1), `pix_data_4tap[31:0]` (32), `ext_data_valid` (1), `ext_defect_63b[62:0]` (63 — unused when `USE_PIXEL_BINNER=1`), `ext_exp_data[47:0]` (48 — unused when `USE_PIXEL_BINNER=1`), `sync_rs485_rxd` (1), `data_rs485_rxd` (1).
* **Outputs (`185` bits total):** `cam_line_trig` (1), `data_rs485_txd` (1), `data_rs485_dir` (1), `ejector_out[62:0]` (63), `ejector_update_pulse` (1), `sync_running` (1), `sync_lost_err` (1), `comm_ok` (1), `merged_defect_lat[62:0]` (63), `merged_valid` (1), `rx_ok_cnt[15:0]` (16), `rx_err_cnt[15:0]` (16), `rx_timeout_cnt[15:0]` (16).

### Critical Hardware-to-RTL Pinout Mismatch Identified (No RTL Modified Now)
1. **Diagnostic & Wide Configuration Bus Pin Explosion:** `rear_node_top` currently exposes `merged_defect_lat[62:0]` (`63` pins), `rx_*_cnt` (`48` pins), `ext_*` (`112` pins, trimmed when `USE_PIXEL_BINNER=1`), and wide timing registers (`39` pins) as raw top-level ports (`> 260` I/O bits total). On a physical mid-size Xilinx FPGA (`~100–200` user I/Os), **only `~105–115` physical I/O pins are actually needed** (`63` ejectors + `34` camera + `4` RS-485 + `2` clk/rst + `~6` LEDs/E-stop).
   * *Recommended Resolution (for Phase 3.7/3.8 once `HW-01` is confirmed):* Add a thin board-level wrapper (or parameter tie-offs + UART/SPI register bank + Vivado ILA for debug) around `rear_node_top` without altering internal functional modules.
2. **Unused Internal Wire:** `data_rs485_re_n_int` in `rear_node_top.v` is intentionally unconnected (`data_rs485_dir` drives external `DE=/RE` from `data_rs485_de_int`); synthesis will emit a benign unused-net info/warning.
3. **BRAM Inference:** `delay_mem[0:511]` (`63`-bit wide) in `ejector_control.v` uses an `initial` zero loop and dual-port pattern (`wr_ptr` write, `rd_ptr` read) compatible with Xilinx `RAMB36E1`/`RAMB18E1` inference (to be verified in Phase 3.10 synthesis).
