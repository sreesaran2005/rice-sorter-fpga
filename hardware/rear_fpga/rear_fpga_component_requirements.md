# Rear FPGA Functional Component Requirements (Provisional — No Final BOM)

**Status:** **PROVISIONAL** — Exact part numbers, package footprints, and voltage/current ratings remain **`PENDING`** pending `HW-01`..`HW-12`.

---

## 1. Xilinx FPGA Device (`HW-01`, `HW-02`, `HW-03`: `PENDING`)
* **Minimum Logic & Memory:** Must accommodate `rear_node_top` (`sync_controller`, `pixel_binner_63ch`, `rear_camera_slave`, `rs485_rx`, `rs485_tx`, `data_buffer_63b`, `ejector_control` with `63` parallel channel FSMs + `512 × 63` circular delay BRAM = `~32 kbits`, i.e., `1 × RAMB36E1` or `2 × RAMB18E1`).
* **Minimum User I/O Count:** `≥ 107` physical GPIO pins (with internal register wrapper for telemetry/config buses), or `≥ 264` if raw `rear_node_top` ports were pinned out directly.
* **Clocking Resources:** `≥ 1` MRCC/SRCC global clock pin (`BUFG`) for `40 MHz` (`clk_40m`); `≥ 1` spare MMCM/PLL for optional `80/160 MHz` expansion or camera deserialization.
* **Configuration Memory:** Master SPI (`QSPI x4`) NOR Flash sized to the confirmed Xilinx FPGA bitstream length (`PENDING HW-01`), plus `14-pin` JTAG programming header.

---

## 2. Clocking & Reset Components
* **System Oscillator:** `40.000 MHz` crystal oscillator (`XO`), frequency stability `≤ ±50 ppm` across industrial operating temperature, low RMS phase jitter, output standard matched to `VCCO` (`HW-03`: `PENDING`).
* **Reset Supervisor (`POR`):** Voltage supervisor monitoring FPGA rails (`VCCINT`, `VCCAUX`, `VCCO`), open-drain/push-pull `rst_n` (`active-LOW`) with `≥ 100 ms` reset timeout, manual pushbutton debounce (`MR#`), and ESD clamp.

---

## 3. RS-485 Link Components (`HW-08`, `HW-09`: `PENDING`)
* **Quantity:** `2` transceivers on Rear board:
  * **Transceiver #1 (`SYNC_DIFF`):** Unidirectional receiver (`/RE` tied to `GND`, `DE` disabled or RX-only device), data rate `≥ 10 Mbps` (prefer `20–50 Mbps` slew headroom for low `200 ns` pulse distortion over `5 m`).
  * **Transceiver #2 (`DATA_DIFF`):** Half-duplex transceiver (`DE` + `/RE` tied together to `data_rs485_dir`), minimum **`10 Mbps`** sustained rate (`20–50 Mbps` recommended for low jitter and future `20 Mbps` MMCM upgrade), fail-safe receiver threshold (`open/idle -> RO = 1`).
* **Galvanic Isolation (`PENDING HW-08`):** Isolated RS-485 transceivers + isolated DC-DC supplies if Front/Rear ground potentials are not bonded.
* **Line Protection & Termination:** `100 Ω` or `120 Ω` (`1%`, `≥ 0.25 W` pulse-rated) differential termination resistor matched to cable `Z0`, fail-safe pull-up/pull-down network (`A` to `VCC`, `B` to `GND`), and bidirectional TVS diode arrays (IEC 61000-4-2 ESD / 61000-4-5 EFT surge).

---

## 4. Rear Camera Front-End (`HW-04`..`HW-07`: `PENDING`)
* **Pixel Interface:** Camera Link deserializer (`MDR26`), or `LVDS_25`/`Sub-LVDS` termination network, or `3.3V` level-translated `4-tap` CMOS header — **PENDING `HW-04`..`HW-06`**.
* **Trigger Buffer (`cam_line_trig`):** Voltage translator or differential `RS-422`/`24V` opto-driver matching camera `EXSYNC` input (**PENDING `HW-07`**).

---

## 5. Ejector Driver & Power Components (`HW-10`..`HW-12`: `PENDING`)
* **63-Channel Driver Array:** `63` independent low-side MOSFETs or multi-channel smart solenoid drivers + gate resistors + `10 kΩ` pull-downs + flyback/TVS clamping (**PENDING `HW-10`/`HW-11`**).
* **Power Regulators:** Multi-rail DC-DC buck converters / LDOs with monotonic sequencing for FPGA rails (`VCCINT`, `VCCBRAM`, `VCCAUX`, `VCCO`), camera rail, RS-485 (`±` isolated rail), and bulk solenoid distribution (**PENDING `HW-12`**).
