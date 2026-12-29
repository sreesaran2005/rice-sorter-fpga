# PHASE 3.3: Front FPGA Hardware Architecture (Provisional)

**Subsystem:** Front Line-Scan Camera Controller (Master Node)  
**RTL Top Module:** [`front_node_top`](../../rtl/front/front_node_top.v)  
**Tools:** Google Antigravity AI + Xilinx Vivado (`2025.1`) ONLY  
**Status:** **PROVISIONAL** — FPGA part (`HW-01`), board (`HW-02`), `VCCO` (`HW-03`), camera interface (`HW-04`..`HW-07`), RS-485 isolation (`HW-08`/`HW-09`), and power supply ratings (`HW-12`) remain **`PENDING`**. No package pins or final BOM part numbers are assigned.

---

## 1. Verified RTL Module Interfaces (`front_node_top` Hierarchy)

Directly verified from the existing RTL sources (zero modifications made):

| Module | Source File | Role on Front FPGA | Key Interface Signals |
|---|---|---|---|
| `front_node_top` | [front_node_top.v](../../rtl/front/front_node_top.v) | Top-level Master wrapper (`LINE_PERIOD_CLKS=2240`, `HALF_BIT_CLKS=2`, `USE_PIXEL_BINNER=1`) | `clk_40m`, `rst_n`, `run_enable`, `ack_enable`, `test_mode`, `exp_cnt_cfg[1:0]`, `defect_thresh[7:0]`, `pix_valid`, `pix_data_4tap[31:0]`, `ext_*`, `cam_line_trig`, `sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd`, `sync_running`, `link_ok`, `link_fault`, counters |
| `sync_controller` (`IS_MASTER=1`) | [sync_controller.v](../../rtl/common/sync_controller.v) | Master `56 µs` line & `ARM/STOP` generator | `master_run_en` $\rightarrow$ `sync_tx_out` (`sync_rs485_txd`), `sync_tx_de` (`1'b1`), `line_start_pulse`, `line_end_pulse`, `line_id[7:0]`, `sync_running` |
| `pixel_binner_63ch` | [pixel_binner_63ch.v](../../rtl/common/pixel_binner_63ch.v) | `4096`-px `4-tap` binner (`1024` clks = `25.6 µs`) | `line_start` (`cam_line_trig`), `pix_valid`, `pix_data[31:0]`, `defect_thresh[7:0]` $\rightarrow$ `defect_valid`, `defect_63b[62:0]`, `defect_pix_cnt[15:0]` |
| `front_camera_master` | [front_camera_master.v](../../rtl/front/front_camera_master.v) | Master line FSM (`DATA_TIMEOUT=1500` clks / `37.5 µs`, `ACK_TIMEOUT=400` clks / `10.0 µs`, `MAX_CONSEC_ERR=8`) | `cam_line_trig`, `cam_data_valid`, `cam_defect_63b[62:0]`, `cam_exp_data[47:0]`, `tx_start`, `tx_ctrl`, `tx_line_id`, `rx_en`, `rx_valid`, `link_ok`, `link_fault` |
| `rs485_tx` | [rs485_tx.v](../../rtl/common/rs485_tx.v) | Packet serializer (`DE_LEAD=4`, `DE_HOLD=4` clks = `100 ns` each) | `tx_start`, `tx_is_ack` (`0`), `tx_ctrl`, `tx_line_id`, `tx_defect_63b`, `tx_exp_cnt`, `tx_exp_data` $\rightarrow$ `rs485_txd`, `rs485_de` (`data_rs485_dir`), `tx_done` |
| `rs485_rx` | [rs485_rx.v](../../rtl/common/rs485_rx.v) | ACK frame receiver (`FRAME_TIMEOUT_CK=800` / `20 µs`) | `rx_en`, `expect_ack` (`1`), `rs485_rxd` $\rightarrow$ `rx_valid`, `rx_crc_err`, `rx_frame_err`, `rx_ctrl`, `rx_line_id` |
| `manchester_enc` | [manchester_enc.v](../../rtl/common/manchester_enc.v) | `10 Mbps` IEEE 802.3 encoder (`50 ns` half-bit) | `bit_valid`, `bit_in`, `next_bit_req`, `manch_out`, `busy` |
| `manchester_dec` | [manchester_dec.v](../../rtl/common/manchester_dec.v) | `4×` oversampled `0xFE` SFD + `[3..5]` edge tracker | `rx_en`, `rx_in` $\rightarrow$ `frame_start`, `bit_valid`, `bit_out`, `eof_pulse`, `manch_err` |
| `crc16_ccitt` | [crc16_ccitt.v](../../rtl/common/crc16_ccitt.v) | Bit-serial CRC-16 (`0x1021`, init `0xFFFF`) | `init`, `bit_en`, `bit_in` $\rightarrow$ `crc_out[15:0]`, `crc_ok` |

---

## 2. Detailed Front FPGA Hardware Architecture (13 Subsystems)

### 2.1 Camera Input Interface (`HW-04`: `PENDING`)
Because the physical camera interface is `PENDING`, three provisional front-end hardware topologies are supported:

| Option | Front-End Hardware Interface | Advantages | Disadvantages |
|---|---|---|---|
| **Alt A (Provisional Baseline)** | Parallel `4-tap × 8-bit` LVCMOS (`32` data + `pix_valid` + `pclk`) via header/level-shifters | Direct 1:1 connection to `pixel_binner_63ch` (`25.6 µs`); lowest FPGA logic complexity | High pin count (`~35` pins) and short cable reach (`< 0.3 m`) |
| **Alt B (Industrial Camera Link)** | `MDR26` connector + external Channel Link deserializer IC (`28-bit` LVDS $\rightarrow$ parallel CMOS) | Standard industrial line-scan camera ecosystem; `CC1` trigger built into cable | Requires external deserializer IC + `100 Ω` termination |
| **Alt C (Direct FPGA LVDS/Sub-LVDS)** | Differential `LVDS_25` / `Sub-LVDS` pairs into FPGA `ISERDESE2` + `MMCME2` | Minimum external ICs; high speed | Requires `VCCO = 2.5V` (for `LVDS_25`) or `1.8V` bank + complex CDR/training RTL |

### 2.2 Pixel Data Input (`HW-05`, `HW-06`: `PENDING`)
* **When `USE_PIXEL_BINNER = 1`:** Accepts `pix_data_4tap[31:0]` (`4` parallel `8-bit` pixels/clock) qualified by `pix_valid` (`1,024` beats = `4,096` pixels).
* **When `USE_PIXEL_BINNER = 0`:** Bypass mode accepts pre-processed `ext_defect_63b[62:0]`, `ext_exp_data[47:0]`, and `ext_data_valid` from an external ISP or smart camera head.
* *Timing constraint note:* If the selected camera uses `2 taps @ 40 MHz` (`51.2 µs`), an MMCM `80 MHz` (`20 Mbps`) RS-485 upgrade or 1-line pipelining will be required; `1 tap @ 40 MHz` (`102.4 µs`) cannot meet `56 µs`.

### 2.3 Camera Pixel Clock (`HW-07`: `PENDING`)
* **Synchronous Case:** Camera shares or locks to the Front FPGA `40 MHz` clock (`pclk = clk_40m`), feeding `pix_data_4tap` directly into `pixel_binner_63ch`.
* **Asynchronous Case (if camera drives its own `pclk`):** An FPGA dual-clock Block-RAM FIFO (`pclk` write domain $\rightarrow$ `clk_40m` read domain) must be inserted ahead of `pixel_binner_63ch` with `create_clock` constraints on `pclk` and `set_clock_groups -asynchronous`.

### 2.4 Camera Synchronization Signals (`HW-07`: `PENDING`)
* **Trigger Output:** `cam_line_trig` (`1`-clock `25 ns` active-HIGH pulse per `56 µs` line) drives the camera sensor's `EXSYNC` / line-trigger input.
* **Hardware Conditioning:** Because camera trigger voltage (`3.3V` CMOS, `5V` TTL, `RS-422` differential, `24V` opto-isolated, or Camera Link `CC1`) is `PENDING`, an external **programmable/selectable trigger buffer or differential line driver** (plus pulse stretcher if camera minimum `EXSYNC` width `> 25 ns`) sits between the FPGA output pin and the camera connector.

### 2.5 40 MHz FPGA Clock (`clk_40m`)
* **Source:** Dedicated **`40.000 MHz`** low-jitter (`≤ ±50 ppm` stability, `< 5 ps` RMS jitter) crystal oscillator (`XO`) powered from a filtered `LDO` rail (`VCCO` matched, `PENDING` `HW-03`).
* **FPGA Routing:** Connected to a dedicated **MRCC / SRCC** global clock-capable input pin, buffered internally via `IBUF` $\rightarrow$ `BUFG` to distribute `clk_40m` (`25.000 ns` period) across all Front RTL flip-flops.
* **MMCM Headroom:** An unused `MMCME2` / `PLLE2` site should remain reserved in case `HW-06` requires `80 MHz` (`20 Mbps`) or `160 MHz` internal pixel deserialization.

### 2.6 Reset Circuit (`rst_n`)
* **Hardware Supervisor:** Precision voltage supervisor / Power-On Reset (`POR`) IC monitoring `VCCINT`, `VCCAUX`, and `VCCO`, holding `rst_n` (`active-LOW`) asserted for `≥ 100–200 ms` after all rails stabilize.
* **Manual / PLC Reset:** Pushbutton + Schmitt-trigger / RC debounce OR-wired into the supervisor `MR#` pin.
* **ESD Protection:** TVS diode + series resistor on external reset/control headers (`run_enable`, `ack_enable`, `test_mode`).

### 2.7 Pixel Processing Interface (`pixel_binner_63ch`)
* Triggered on `cam_line_trig` (`line_start`), resets channel tracker (`ch_idx = 0`, `pix_in_ch = 0`), evaluates `4` pixels/clk (`cur_pix < defect_thresh`), assigns `Ch 0..61` (`65 px` each) and `Ch 62` (`66 px` = `4,096` total), and asserts `defect_valid` on beat `1023` (`25.6 µs`).

### 2.8 63-Channel Defect Detection Interface
* `cam_defect_63b[62:0]` and `cam_exp_data[47:0]` (`{defect_pix_cnt[15:0], 32'd0}` in binner mode) latch into `front_camera_master` on `cam_data_valid`.
* If `cam_data_valid` fails to arrive within `37.5 µs` (`DATA_TIMEOUT_CLKS = 1500`), `front_camera_master` transmits a fault-flagged zero packet (`FLAGS[2] = 1`) and increments `cam_timeout_cnt`.

### 2.9 RS-485 Transmission Interface (`SYNC_DIFF` & `DATA_DIFF`)
* **Total FPGA I/O Pins Used:** **`4` pins** (`sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd`) — or **`2` pins** if run unidirectionally (`ack_enable = 0`).
* **Pair 1 (`SYNC_DIFF` Driver):** `sync_rs485_txd` feeds an industrial RS-485 transceiver whose `DE` pin is hard-tied HIGH (`VCCO`/`3.3V`) and `/RE` tied HIGH (driver permanently enabled, zero extra FPGA pin). Differential outputs `A/B` connect to `5 m` Pair 1 with `100 Ω / 120 Ω` differential termination + TVS surge clamping (`HW-08`/`HW-09`).
* **Pair 2 (`DATA_DIFF` Half-Duplex Driver):** `data_rs485_txd` connects to transceiver `DI`; `data_rs485_dir` ties externally to **both `DE` and `/RE`** (`1` = TX active, `0` = RX active). `100 ns` (`4`-clock) `DE` lead-in and trailer hold-off prevent truncated edges on the `5 m` bus.

### 2.10 RS-485 Reception Interface (ACK/NACK)
* When `data_rs485_dir = 0`, transceiver receiver `RO` drives `data_rs485_rxd`.
* Fail-safe biasing resistors (`pull-up` on `A` to `3.3V`, `pull-down` on `B` to `GND` at one bus end) hold idle `RO = 1` (`MARK`) during bus turnaround (`250 ns`).
* **Galvanic Isolation (`HW-08`: `PENDING`):** If Front and Rear boards have separate ground potentials, both Pair 1 and Pair 2 transceivers upgrade to **isolated RS-485 transceivers** powered by isolated `3.3V/5V` DC-DC converters across a `2.5–5 kVrms` barrier.

### 2.11 Front-to-Rear Communication
* **Pair 1 (`SYNC_DIFF`):** `0` continuous = `STOP`; `400 ns` `1` = `ARM`; `200 ns` `0` pulse every `56 µs` = `LINE_SYNC`.
* **Pair 2 (`DATA_DIFF`):** `10 Mbps` Manchester Forward frame (`8b 0xFE + 8b Ctrl + 8b LineID + 64b Defect + 16b Exp [default] + 16b CRC16` = `120 bits` = `12.0 µs` + `0.2 µs` `DE` guard).

### 2.12 Rear-to-Front ACK/NACK Reception
* After `tx_done`, `front_camera_master` enters `FC_WAIT_ACK` (`rx_en = 1`, `400`-clk = `10.0 µs` timeout).
* Receives Rear's `40-bit` (`4.0 µs`) Manchester ACK (`0xA*` + matching `cur_line_id`) or NACK (`0x5*`). Eight consecutive ACK/CRC/timeout failures assert `link_fault` for machine PLC/HMI alerting.

### 2.13 FPGA Power & Configuration Interface (`HW-01`, `HW-02`, `HW-03`, `HW-12`: `PENDING`)
* **Power Tree (Provisional 7-Series Xilinx Template):**
  * `VCCINT` (`1.0V` core logic & BRAM)
  * `VCCBRAM` (`1.0V`, can share filtered `VCCINT` rail per device datasheet)
  * `VCCAUX` (`1.8V` auxiliary / clock buffers / I/O pre-drivers)
  * `VCCO` (`PENDING` — `3.3V` HR bank preferred for direct `3.3V` RS-485 & status I/O; `1.8V`/`2.5V` if required by camera LVDS bank)
  * Monotonic power-on sequencing (`VCCINT` $\rightarrow$ `VCCBRAM` $\rightarrow$ `VCCAUX` $\rightarrow$ `VCCO`) + decoupling capacitors (`100 nF` + `4.7 µF` + bulk).
* **Configuration & Debug:**
  * `JTAG` header (`TCK`, `TMS`, `TDI`, `TDO`, `VREF`, `GND`) compatible with Xilinx Platform Cable / Digilent JTAG-HS.
  * Master SPI (`QSPI x4`) NOR Flash for autonomous non-volatile boot on machine power-up (`M[2:0] = 3'b001`).
  * Configuration status pins (`PROGRAM_B`, `INIT_B`, `DONE` LED) and diagnostic LEDs (`sync_running`, `link_ok`, `link_fault`).

---

## 3. Front FPGA Hardware Block Diagrams

### 3.1 System Signal Flow Diagram (Requested Chain)
```text
+-----------------------+
|     Camera Sensor     |  (4096 pixels/line, 56 us line rate, optical Front view)
+-----------+-----------+
            |  Pixel Bus (4-tap / Camera Link / LVDS - PENDING HW-04..06)
            v
+-----------------------+
|   Camera Interface    |  Level Translation / Deserializer / EXSYNC Buffer (PENDING HW-07)
+-----------+-----------+
            |  pix_data_4tap[31:0], pix_valid, clk_40m <-- cam_line_trig
            v
+-----------------------+       +---------------------+
|   Front Xilinx FPGA   | <---> | 40 MHz XO + POR rst |
|    (front_node_top)   | <---> | QSPI Flash + JTAG   |
+-----------+-----------+       +---------------------+
            |  (Internal: pixel_binner_63ch)
            v
+-----------------------+
|   Pixel Processing    |  4096 px @ 4 px/clk = 1024 clks (25.6 us) vs defect_thresh[7:0]
+-----------+-----------+
            |  cam_defect_63b[62:0] + cam_exp_data[47:0] + cam_data_valid
            v
+-----------------------+
| 63-Channel Defect Data|  front_camera_master + rs485_tx/rx + manchester + crc16_ccitt
+-----------+-----------+
            |  4 DIO pins: sync_rs485_txd | data_rs485_txd, data_rs485_dir, data_rs485_rxd
            v
+-----------------------+
|   RS-485 Transceiver  |  Pair 1: SYNC TX (DE=1) | Pair 2: DATA Half-Duplex (DE=/RE=DIR)
| (+ Isolation PENDING) |  100/120 ohm Termination + Fail-Safe Bias + TVS ESD Clamps
+-----------+-----------+
            |  2 Differential Pairs (4 wires + Shield/GND, 10 Mbps Manchester)
            v
+-----------------------+
|  5-Metre Comm Cable   |  Industrial Shielded Twisted-Pair (Cat5e/6 or RS-485 Cable)
+-----------+-----------+
            |
            v
+-----------------------+
|       Rear FPGA       |  Slave Sync + Merger + 63-Ch Ejector Controller (rear_node_top)
+-----------------------+
```

### 3.2 Detailed Internal Front FPGA & Board Architecture
```mermaid
flowchart TB
    subgraph PWR_CFG["Power, Clock & Config (PENDING HW-01..03, HW-12)"]
        XO["40.000 MHz XO (+/-50 ppm)"] --> CLK_PIN["MRCC/SRCC + BUFG"]
        SUP["POR Voltage Supervisor + Debounce"] --> RST_PIN["rst_n"]
        FLASH["QSPI NOR Flash + JTAG"] <--> CFG["FPGA Config Bank"]
        PS["Input Rail -> VCCINT / VCCBRAM / VCCAUX / VCCO"]
    end

    subgraph CAM_FE["Camera Front-End (PENDING HW-04..07)"]
        SENS["Front 4096-px Line-Scan Camera"] --> PHY["Camera Interface / Deserializer / Level Shift"]
        TRIG_DRV["EXSYNC Trigger Buffer"] --> SENS
    end

    subgraph FPGA["Front Xilinx FPGA (front_node_top)"]
        SYNC_M["sync_controller (IS_MASTER=1)<br/>56 us line_start_pulse + line_id"]
        BIN["pixel_binner_63ch<br/>4-tap @ 40 MHz -> 63b (25.6 us)"]
        FSM["front_camera_master<br/>Timeout + ACK Monitor"]
        TX["rs485_tx + manchester_enc + crc16_ccitt"]
        RX["rs485_rx + manchester_dec + crc16_ccitt"]

        CLK_PIN --> SYNC_M & BIN & FSM & TX & RX
        RST_PIN --> SYNC_M & BIN & FSM & TX & RX
        SYNC_M --> FSM
        FSM -- "cam_line_trig" --> BIN
        FSM -- "cam_line_trig" --> TRIG_DRV
        PHY -- "pix_data_4tap / pix_valid" --> BIN
        BIN -- "63b + exp + valid" --> FSM
        FSM --> TX
        RX --> FSM
    end

    subgraph LINK_PHY["5m RS-485 Interface (Isolation PENDING HW-08, HW-09)"]
        T1["RS-485 Driver #1 (DE=VCCO)<br/>SYNC_DIFF (Pair 1)"]
        T2["RS-485 Half-Duplex #2 (DE=/RE=DIR)<br/>DATA_DIFF (Pair 2)"]
        TERM1["Termination + TVS ESD"]
        TERM2["Termination + Fail-Safe Bias + TVS"]
        SYNC_M -- "sync_rs485_txd" --> T1 --> TERM1
        TX -- "data_rs485_txd / dir" --> T2 --> TERM2
        TERM2 --> T2 -- "data_rs485_rxd" --> RX
    end

    TERM1 -- "Pair 1: SYNC_DIFF (5 m)" --> REAR["To Rear FPGA"]
    TERM2 <-- "Pair 2: DATA_DIFF (5 m)" --> REAR
```

---

## 4. Phase 3.3 Provisional Design Trade-Offs & Dependencies

1. **FPGA I/O Pin Budget on Front Node (`front_node_top`):**
   * Fixed minimum core pins: `2` (`clk_40m`, `rst_n`) + `4` RS-485 (`sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd`) + `1` camera trigger (`cam_line_trig`) + `3` status LEDs (`sync_running`, `link_ok`, `link_fault`) + `1` control (`run_enable`) = **`11` pins** + camera pixel bus (`~34` pins for 4-tap `8b`, or `4–12` LVDS pairs for serialized camera). Any small Xilinx 7-series device (`≥ 100` user I/Os) has abundant I/O margin for the Front FPGA.
2. **Blocking `PENDING` Items to Finalize Front PCB & XDC:**
   * `HW-01`/`HW-02`/`HW-03` (FPGA part, board, `VCCO`)
   * `HW-04`..`HW-07` (camera PHY, taps, bit depth, trigger level)
   * `HW-08`/`HW-09` (RS-485 isolation & connector/shielding)
