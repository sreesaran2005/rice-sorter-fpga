# Final System Architecture — Dual-FPGA Rice Sorting Machine

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Date:** 2026-12-04  
**Tools:** Google Antigravity AI, Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`)  
**Status:** Verified RTL & Board-Wrapper Reference Architecture (External Hardware Specs `HW-01`–`HW-12` `PENDING`)

---

## 1. System Overview

The rice sorting machine uses a **dual Xilinx FPGA architecture** to synchronize opposing **Front** and **Rear** `4096`-pixel line scan cameras at a fixed **`56.000 µs` line period (`17.857 kHz`, `2,240` clocks at `40.000 MHz`)** and actuate **63 parallel pneumatic ejector valves** spaced at approximately **`4.2 mm`** across a `~264.6 mm` chute width.

* **Front FPGA ([front_node_top.v](../rtl/front/front_node_top.v) / [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v)):** Acts as the **Synchronization Master** and Front Camera Defect Processor. It generates the `56 µs` master trigger, captures/bins `4096` front pixels into a `63`-bit channel defect vector, and transmits framed Manchester packets with CRC-16-CCITT over differential RS-485 to the Rear FPGA.
* **Rear FPGA ([rear_node_top.v](../rtl/rear/rear_node_top.v) / [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)):** Acts as the **Synchronization Slave**, Rear Camera Defect Processor, Dual-View Merger, and **63-Channel Ejector Controller**. It locks to the incoming `SYNC_DIFF` pulse train, receives and acknowledges Front defect vectors on `DATA_DIFF`, merges Front + Rear decisions (`OR`/`AND`/`FRONT`/`REAR`), delays decisions across the grain free-fall trajectory (`0..511` lines / `0..28.616 ms`), and drives 63 independent valve timing state machines.

---

## 2. Dual-FPGA System Topology

```mermaid
flowchart LR
    subgraph FRONT["Front FPGA Node (Camera Master)"]
        direction TB
        F_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        F_SYNC["ext_input_sync (run/ack/test)"]
        F_CORE["front_node_top (Untouched Core)"]
        F_BIN["pixel_binner_63ch (4096 px -> 63 ch)"]
        F_TX["rs485_tx (10 Mbps Manch + CRC16)"]
        F_SPI --> F_CORE
        F_SYNC --> F_CORE
        F_BIN --> F_CORE
        F_CORE --> F_TX
    end

    FCAM["Front Line Scan Camera (4096 px, PHY PENDING)"] -->|4-tap x 8b + pix_valid| F_BIN
    F_CORE -->|cam_line_trig 56 us| FCAM

    F_CORE -->|"Pair 1: SYNC_DIFF (Unidir Master -> Slave)"| R_CORE
    F_TX <-->|"Pair 2: DATA_DIFF (Half-Duplex 10 Mbps Manch)"| R_RX

    subgraph REAR["Rear FPGA Node (Slave + 63-Ch Ejector Controller)"]
        direction TB
        R_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        R_ESTOP["ext_input_sync (force_ejector_off 50ns)"]
        R_RX["rs485_rx + rear_camera_slave"]
        R_BIN["pixel_binner_63ch (4096 px -> 63 ch)"]
        R_BUF["data_buffer_63b (OR/AND/FRONT/REAR)"]
        R_EJ["ejector_control (Golden FF or BRAM v2)"]
        R_CORE["rear_node_top / rear_node_top_bram_v2"]
        R_SPI --> R_CORE
        R_ESTOP --> R_CORE
        R_RX --> R_BUF
        R_BIN --> R_BUF
        R_BUF --> R_EJ
    end

    RCAM["Rear Line Scan Camera (4096 px, PHY PENDING)"] -->|4-tap x 8b + pix_valid| R_BIN
    R_CORE -->|cam_line_trig 56 us| RCAM
    R_EJ -->|"ejector_out[62:0] (63 ch)"| VALVES["63-Ch Solenoid Driver Stage (HW-10 PENDING)"]
    R_CORE -->|hw_drv_en + Ext NC E-Stop| VALVES
```

---

## 3. Front-to-Rear RS-485 Communication Architecture (`5 m` Cable)

The inter-board link uses **two differential RS-485 pairs** engineered for deterministic `56 µs` cycle timing across a **`5 m`** shielded twisted-pair cable (`HW-08`, `HW-09`):

### 3.1 Pair 1: `SYNC_DIFF` (Unidirectional Master $\rightarrow$ Slave)
Implemented by [sync_controller.v](../rtl/common/sync_controller.v) (`LINE_PERIOD_CLKS = 2240` at `40.000 MHz`):
* **IDLE / STOP:** Driven continuously `0`. A LOW duration `>= 32` clocks (`800 ns`, `STOP_THRESH_CLKS = 32`) signals controlled shutdown and triggers Rear `STOP`-drain.
* **ARM (`M_ARM`):** Driven `1` for `ARM_LEAD_CLKS = 16` (`400 ns`; Rear arms after `>= 8` clocks HIGH) before the first `LINE_SYNC` pulse, resetting `line_id` to `8'd0`.
* **LINE_SYNC:** `SYNC_PULSE_CLKS = 8` clocks (`200 ns`) active-LOW pulse once every `2,240` clocks (`56.000 µs`). Slave synchronizes input via a 2-FF synchronizer + glitch filter (`>= 4` clks).
* **Line Boundaries:** `line_start_pulse` fires at cycle `0`; `line_end_pulse` fires at cycle `2224` (`55.600 µs`) as the deterministic latch/execution boundary.
* **Watchdog:** If no `LINE_SYNC` arrives within `WATCHDOG_CLKS = 2560` clocks (`64.000 µs`) while running, the Rear slave asserts `sync_lost_err`, exits `sync_running`, and drops `hw_drv_en`.

### 3.2 Pair 2: `DATA_DIFF` (Half-Duplex `10.000 Mbps` Manchester)
* **Physical Encoding ([manchester_enc.v](../rtl/common/manchester_enc.v), [manchester_dec.v](../rtl/common/manchester_dec.v)):** `HALF_BIT_CLKS = 2` at `40 MHz` (`50 ns` half-bit, `100 ns` bit = `10.000 Mbps`), IEEE 802.3 convention (`0` = `1->0`, `1` = `0->1`). The `4x` oversampling decoder locks on Preamble `0xFE` (`11111110`) and tracks half-bit edge intervals within `[3..5]` clocks (`75..125 ns`).
* **Integrity Check ([crc16_ccitt.v](../rtl/common/crc16_ccitt.v)):** Polynomial `0x1021`, seed `0xFFFF`, MSB-first, zero-residual verification (`crc_ok = (crc_out == 16'h0000)`).
* **Frame Formats ([rs485_tx.v](../rtl/common/rs485_tx.v), [rs485_rx.v](../rtl/common/rs485_rx.v)):**
  * **Forward Data Frame (`tx_is_ack = 0`):** `8b` Preamble (`0xFE`) + `8b` `Ctrl` + `8b` `LineID` + `64b` `{1'b0, defect_63b}` + `0/16/32/48b` Expansion (`tx_exp_cnt = 2'b00..2'b11`) + `16b` `CRC16` = **`104` to `152` bits** (`10.4 µs` to `15.2 µs`, default `exp=1` = `120` bits = `12.0 µs`).
  * **Reverse ACK Frame (`tx_is_ack = 1`):** `8b` Preamble (`0xFE`) + `8b` `AckStatus` (`4'hA` ACK or `4'h5` NACK) + `8b` `EchoLineID` + `16b` `CRC16` = **`40` payload+CRC bits + `8b` preamble = `48` bits** (`4.8 µs`).
* **Bus Turnaround & Timeouts ([front_camera_master.v](../rtl/front/front_camera_master.v), [rear_camera_slave.v](../rtl/rear/rear_camera_slave.v)):**
  * RS-485 driver lead/hold guards: `DE_LEAD_CLKS = 4` (`100 ns`), `DE_HOLD_CLKS = 4` (`100 ns`).
  * Rear turnaround delay before sending ACK/NACK: `10` clocks (`250 ns`).
  * Total line-cycle budget (`4-tap` camera readout `25.6 µs` + forward TX `12.0–15.2 µs` + turnaround + ACK `4.8 µs` + guards) $\approx$ `43–47 µs`, leaving **`~9–13 µs` headroom** inside each `56.0 µs` scan line.
  * Protocol watchdogs: `37.5 µs` camera timeout (`1500` clks), `10.0 µs` ACK timeout (`400` clks), `20.0 µs` RX frame timeout (`800` clks), and `MAX_CONSEC_ERR = 8` consecutive failures raising `link_fault`.

---

## 4. Camera Pixel Acquisition & 63-Channel Binning

Both nodes incorporate [pixel_binner_63ch.v](../rtl/common/pixel_binner_63ch.v):
* **Provisional Camera Bus (`HW-04`–`HW-07` `PENDING`):** `4-tap × 8-bit` (`pix_data_4tap[31:0]` + `pix_valid`) synchronous to `clk_40m` (`4096 / 4 = 1024` clocks = **`25.600 µs`** readout per `56 µs` line).
* **Divider-Free Channel Mapping:** Maps `4,096` pixels onto `63` ejector channels without integer division:
  * **Channels `0..61`:** `65` pixels per channel ($62 \times 65 = 4030$ px).
  * **Channel `62`:** `66` pixels ($4030 + 66 = 4096$ px total).
* **Defect Rule:** Any single pixel across any of the 4 taps whose unsigned 8-bit intensity satisfies `pixel >= defect_thresh` sets the corresponding bit in the `63`-bit line vector `defect_vec_63b`. (`bypass` external vector mode is also supported via `USE_PIXEL_BINNER = 0`).

---

## 5. Rear Decision Merging & 63-Channel Ejector Control

### 5.1 Front/Rear Line Alignment & Merging ([data_buffer_63b.v](../rtl/rear/data_buffer_63b.v))
At `line_end_pulse` (`55.6 µs`), double-buffered registers pair the arriving/matched Front `defect_63b` with the Rear local `defect_63b`:
* `merge_mode = 2'b00`: `FRONT | REAR` (OR — default max sensitivity)
* `merge_mode = 2'b01`: `FRONT & REAR` (AND — dual-confirmation)
* `merge_mode = 2'b10`: `FRONT` only
* `merge_mode = 2'b11`: `REAR` only
* If the Front frame for the current `line_id` is lost, `failsafe_front_zero` optionally forces Front bits to `0` so Rear inspection can continue without false full-row ejection.

### 5.2 Delay Memory (`512 × 63`-Bit Circular Buffer)
To compensate for gravity free-fall between the optical inspection line and the pneumatic valve nozzle bank, decisions pass through a **`512 × 63`-bit circular ring buffer** supporting programmable delays of **`0..511` lines (`0` to `28.616 ms`)**:
* **Golden Reference ([ejector_control.v](../rtl/rear/ejector_control.v) — Untouched Core):** Uses an asynchronous-reset `32,256`-bit register array (`reg [62:0] delay_ring [0:511]`). Clear zero state on reset, `34,589` FFs and `12,748` LUTs across `rear_node_top`.
* **Phase 3.10 Hardened BRAM Candidate ([ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v)):** Replaces the FF array with `(* ram_style = "block" *)` Dual-Port BRAM (`1 × RAMB36E1`, `RAM_MODE = SDP`, `READ_WIDTH_A = 72`, `WRITE_WIDTH_B = 72`), reducing Rear core registers by **`94.5%`** (`34,589` $\rightarrow$ `1,902` FFs) and LUTs by **`77.9%`** (`12,748` $\rightarrow$ `2,814` LUTs) while fixing two subtle Phase 3.9 hazards:
  1. **Reset-Gated BRAM Write Enable:** `if (rst_n && decision_valid)` guarantees reset assertion cannot corrupt initialized BRAM contents.
  2. **Post-Reset Stale-Entry Guard:** A `10`-bit `valid_fill_cnt` (`0..512`) tracks rows written since reset; if `flight_delay_lines != 0` and `valid_fill_cnt < flight_delay_lines`, `slot_is_valid` masks un-written ring entries to `63'd0` without needing a `512`-cycle clear loop.

### 5.3 Parallel Valve Timing State Machines (`63` Channels)
Each channel runs an independent 3-state FSM clocked by `line_tick_ev`:
* **`V_IDLE` $\rightarrow$ `V_ON`:** Fires when `eject_enable = 1`, `!force_all_off`, and delayed defect bit `= 1`, latching for **`pulse_on_lines` (`DEF_ON_LINES = 125` lines = `7.000 ms`, spec `>= 6 ms`)**. Retriggering while `V_ON` extends the pulse cleanly from remaining duration.
* **`V_ON` $\rightarrow$ `V_GUARD`:** Closes valve for **`close_guard_lines` (`DEF_OFF_LINES = 90` lines = `5.040 ms`, spec `>= 5 ms`)** pneumatic recovery time before re-firing.
* **Autonomous `STOP`-Drain ([rear_node_top.v](../rtl/rear/rear_node_top.v) / [rear_node_top_bram_v2.v](../rtl/experimental_p310/rear_node_top_bram_v2.v)):** When `sync_running = 0` after a normal `STOP`, `eject_enable` deasserts so no new defects trigger, while an internal `2,240`-clock (`56.0 µs`) tick continues advancing all active `V_ON`/`V_GUARD` timers until every nozzle closes cleanly.

---

## 6. Board Wrappers, SPI Configuration & Safety Architecture (Phase 3.10)

All board-level integration logic resides outside the untouched 14 core files in [rtl/experimental_p310/](../rtl/experimental_p310):

### 6.1 Pin Consolidation & SPI Mode-0 Register Bank ([spi_reg_slave_v2.v](../rtl/experimental_p310/spi_reg_slave_v2.v))
Moving static configuration and 16-bit counters onto a **24-bit SPI Mode-0 slave (`CPOL=0, CPHA=0`, `1b R/W + 1b X + 6b Addr + 16b Data`, provisional `SCK <= 2.0 MHz`)** reduces FPGA signal pin count from `216` $\rightarrow$ **`50` pins** (Front) and `372` $\rightarrow$ **`112` pins** (Rear). Phase 3.10 hardened `spi_reg_slave_v2` adds `(cs_sync[1] && !sck_rising)` to prevent fast `CS_N` release (`>= 10 ns`) from dropping bit `23`, plus `frame_done` saturation after 24 clocks.

* **Front Wrapper Register Map ([front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v)):**
  * `6'h00`: `{cfg_soft_test_mode, cfg_soft_ack_en, cfg_soft_run_en, cfg_spi_override}` (R/W)
  * `6'h01`: `{cfg_exp_cnt[1:0], cfg_defect_thresh[7:0]}` (R/W)
  * `6'h08`: Status `{test_mode_sync, ack_en_sync, run_en_sync, link_fault, link_ok, sync_running}` (RO)
  * `6'h09..6'h0B`: `tx_frame_cnt`, `ack_ok_cnt`, `ack_err_cnt` (RO)
* **Rear Wrapper Register Map ([rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)):**
  * `6'h00`: `{update_seen_flag (W1C bit4), cfg_soft_force_off, cfg_failsafe_front_zero, cfg_merge_mode[1:0]}` (R/W)
  * `6'h01`: `cfg_defect_thresh[7:0]` (R/W)
  * `6'h02`: `cfg_flight_delay_lines[8:0]` (`0..511`, R/W)
  * `6'h03`: `cfg_pulse_on_lines[9:0]` (R/W)
  * `6'h04`: `cfg_close_guard_lines[9:0]` (R/W)
  * `6'h08`: Status `{hw_drv_en, force_off_sync, comm_ok, sync_lost_err, sync_running}` (RO)
  * `6'h09..6'h0B`: `rx_ok_cnt`, `rx_err_cnt`, `rx_timeout_cnt` (RO)
  * `6'h0C..6'h0F`: `merged_defect_snap[62:0]` 4×16-bit telemetry snapshot (RO)

### 6.2 Multi-Layered Safety & Switch Synchronization ([ext_input_sync.v](../rtl/experimental_p310/ext_input_sync.v))
* All mechanical/PLC inputs use `(* ASYNC_REG = "TRUE" *)` `2-FF` synchronizers with asymmetric debounce (`SW_DEB_CLKS = 40000` = `1.000 ms`):
  * **`force_ejector_off` (Rear):** Fail-safe reset state `= 1`, **immediate 2-FF assertion (`50 ns` FPGA latency)** when triggered, and `1.000 ms` debounced release so switch contact bounce cannot prematurely re-arm valves.
  * **`run_enable_pin` (Front):** `1.000 ms` debounced START (`ASSERT_DEB_CLKS = 40000`), fast `50 ns` STOP (`DEASSERT_DEB_CLKS = 1`).
* **`hw_drv_en` Interlock:** Registered `!(force_off_sync || cfg_soft_force_off || sync_lost_err)` output driving external gate-driver/contactor power enable (designed to be externally hardware-ANDed with a normally-closed E-stop loop).
* **Asynchronous Reset Safety:** All 63 `ejector_out` channels and `hw_drv_en` clear asynchronously to `0` on `!rst_n`.

---

## 7. Open Hardware Boundaries (`PENDING`)

Detailed hardware studies in `hardware/` remain bounded by external selections tracked in [FINAL_HARDWARE_STATUS.md](FINAL_HARDWARE_STATUS.md):
* **FPGA Part, Package & Carrier Board (`HW-01`–`HW-03`):** `PENDING` (`XC7S50`, `XC7A50T`, `XC7A100T`, `XC7A35T` capacity verified; `xc7a50tfgg484-1` used strictly for Vivado OOC benchmarks; no package pins assigned).
* **Cameras & Optics (`HW-04`–`HW-07`):** `PENDING` (provisional `4-tap × 8-bit @ 40 MHz` interface assumed; async `pclk` CDC FIFO required if camera clock differs from `clk_40m`).
* **RS-485 & Solenoid Actuation (`HW-08`–`HW-12`):** `PENDING` (galvanic isolation, cable part, 12/24 VDC solenoid datasheet, simultaneous valve count $N_{sim}$, and main PSU wattage pending PCB prototyping).
