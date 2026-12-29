# Rear FPGA Board-Level Integration Guide (Phase 3.8)

**Top Wrapper Module:** [`rear_board_wrapper`](../../rtl/wrappers/rear_board_wrapper.v) (instantiates untouched [`rear_node_top`](../../rtl/rear/rear_node_top.v))  
**Provisional XDC:** [rear_board_wrapper_provisional.xdc](../../constraints/rear_board_wrapper_provisional.xdc)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **PROVISIONAL BOARD INTEGRATION — PACKAGE PINS & `HW-01..HW-12` REMAIN `PENDING`**

---

## 1. Purpose & Physical Pin Consolidation (`372` Raw Bits $\rightarrow$ `112` Pins)

Raw `rear_node_top.v` exposes **`372` port bits** (`190` inputs + `182` outputs) for standalone simulation and testing. [`rear_board_wrapper`](../../rtl/wrappers/rear_board_wrapper.v) preserves `rear_node_top` untouched inside a board-level SPI register shell ([spi_reg_slave.v](../../rtl/wrappers/spi_reg_slave.v)), reducing external FPGA I/O count to **`112` user I/O pins**:

| Interface Group | Wrapper Signal(s) | Dir | Pins | Mapping & Hardware Notes |
|---|---|---|---|---|
| **Clock & Reset** | `clk_40m`, `rst_n` | IN | `2` | `40.000 MHz` XO (`≤ ±50 ppm`) into `MRCC`/`SRCC`; active-LOW POR supervisor (`≥ 100 ms`) |
| **Hardware E-Stop & Enable** | `force_ejector_off`, `hw_drv_en` | IN/OUT | `2` | `force_ejector_off=1` clears `ejector_out=0`; registered `hw_drv_en = !(force_ejector_off \|\| cfg_soft_force_off \|\| sync_lost_err)` gates external driver supply/optos (`0` during reset) |
| **Camera Bus (`4-Tap`)** | `pix_data_4tap[31:0]`, `pix_valid`, `cam_line_trig` | IN/OUT | `34` | `32` pixel + `1` `pix_valid` + `1` `EXSYNC` trigger (`PENDING HW-04..HW-07`) |
| **5 m RS-485 Link** | `sync_rs485_rxd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd` | IN/OUT | `4` | Pair 1 RX (`/RE=GND` ext) + Pair 2 Half-Duplex (`DE=/RE=data_rs485_dir`, `10 kΩ` pull-up on `RO`) (`PENDING HW-08..09`) |
| **63-Channel Ejectors** | `ejector_out[62:0]` | OUT | **`63`** | Single-clock simultaneous update; split across `2` `50`-pin `HR` banks (`32 + 31`), `10 kΩ` external pull-downs + `PUDC_B = VCCO_0` (`PENDING HW-01/HW-10/HW-11`) |
| **Status LEDs / Alarms** | `sync_running`, `sync_lost_err`, `comm_ok` | OUT | `3` | Operational/fault indicators (`64 µs` sync watchdog triggers `sync_lost_err` & Safe-OFF) |
| **Board SPI Bus** | `spi_cs_n`, `spi_sck`, `spi_mosi`, `spi_miso` | IN/OUT | `4` | `SCK ≤ 4 MHz` Mode 0; exposes `merge_mode`, `failsafe_front_zero`, `defect_thresh`, `flight_delay_lines`, `pulse_on_lines`, `close_guard_lines`, `rx_*_cnt`, `merged_defect_snap[62:0]` |
| **Total Wrapper User I/O** | — | — | **`112`** | *(Plus `Bank 0` JTAG `4` + QSPI Flash `6` dedicated config pins)* |

---

## 2. Rear Board Integration Architecture (Editable Mermaid)

```mermaid
flowchart LR
    subgraph EXT_REAR["Rear Board Peripherals (Hardware Specs PENDING)"]
        XO_R["40 MHz XO + POR rst_n"]
        ESTOP["Hardware E-Stop Contactor"] --> SAFE
        MCU_R["Host HMI / PLC<br/>(4-Wire SPI <= 4 MHz)"]
        CAM_R["Rear 4096-px Camera<br/>(4-Tap / CL / LVDS PENDING)"]
        PHY_R["RS-485 PHYs<br/>Pair 1 RX + Pair 2 DATA"]
    end

    subgraph FPGA_R["rear_board_wrapper (112 User I/Os)"]
        REGS_R["spi_reg_slave + Config/Telemetry Bank<br/>delay, on/off lines, thresh, merge, counters, 63b snap"]
        SAFE["hw_drv_en Safety Interlock<br/>(rst_n & !force_off & !sync_lost)"]
        CORE_R["Untouched RTL Core:<br/>rear_node_top<br/>(372 raw ports internalized)"]
        XO_R --> CORE_R & REGS_R & SAFE
        MCU_R <-->|"spi_cs_n/sck/mosi/miso"| REGS_R
        REGS_R -->|"40b Config"| CORE_R
        CORE_R -->|"113b Telemetry"| REGS_R
        CAM_R <-->|"34 Camera Pins"| CORE_R
        PHY_R <-->|"4 RS-485 Pins"| CORE_R
        CORE_R -->|"ejector_out[62:0]"| DRV["63-Ch Driver Stage + 10k Pull-Downs"]
        SAFE -->|"hw_drv_en"| DRV
    end
```

---

## 3. Dual-Bank Partitioning & Pre-Configuration Safety (`PUDC_B`)

1. **Multi-Bank Splitting:** Because Xilinx 7-series `HR` banks have at most `50` pins (`< 63`), `ejector_out[62:0]` **must span two `HR` banks** (e.g., `32` channels in `Bank 15` and `31` channels in `Bank 35` at identical `3.3V` driver `VCCO`), isolating nozzle return inductance from a dedicated camera voltage bank (`Bank 34`: `3.3V` / `2.5V` / `1.8V`) and RS-485/config bank (`Bank 14`: `3.3V`).
2. **Pre-Configuration Pull-Down Guarantee:** During power-up and bitstream loading, tying physical **`PUDC_B = VCCO_0`** disables internal FPGA weak pull-ups so external `10 kΩ` pull-downs reliably hold all `63` gates/optocouplers **OFF**. `hw_drv_en` stays `0` until `rst_n` releases and E-stop/sync faults are clear.

---

## 4. Vivado 2025.1 Verification Summary (`rear_board_wrapper`)

### Synthesized Result (OOC Benchmark `xc7a50tfgg484-1`, Speed `-1`)
From [phase3_8_vivado_ooc.log](../../reports/phase3_8_vivado_ooc.log) (lines `1500–1856`, `0` errors, `0` critical warnings):

| Configuration | Slice LUTs | Slice Registers (FFs) | F7 / F8 Muxes | Block RAM Tiles | `WNS` (`@ 40 MHz`) | `WHS` |
|---|---|---|---|---|---|---|
| `rear_node_top` (Phase 3.7 baseline, raw `372` ports) | `12,701` (`38.96%`) | `34,605` (`53.08%`) | `4,284` / `2,016` | `0` | `n/a` | `n/a` |
| **`rear_board_wrapper`** (Unmodified core + `spi_reg_slave`) | **`12,571` (`38.56%`)** | **`34,763` (`53.32%`)** | **`4,262` / `1,960`** | **`0`** | **`+17.616 ns`** | **`+0.108 ns`** |
| **Optional Experimental BRAM Wrapper** (`rear_board_wrapper_bram_exp`) | **`2,764` (`8.48%`)** | **`1,989` (`3.05%`)** | **`15` / `0`** | **`1 × RAMB36E1`** | **`+18.944 ns`** | **`+0.108 ns`** |

*(See [fpga_memory_optimization_report.md](../fpga_memory_optimization_report.md) for full `FF` vs. `BRAM` comparison; original `ejector_control.v` remains untouched in `rear_board_wrapper`.)*

### Simulated Result (`Vivado xsim v2025.1.0`)
* **`tb_wrapper_and_spi` ([phase3_8_xsim_exp.log](../../reports/phase3_8_xsim_exp.log)):** Verified `hw_drv_en = 0` under reset, `24-bit` SPI write/readback (`0x01` $\rightarrow$ `0x0078`), synchronized `Front Ch0 + Rear Ch30` OR-merge firing on `ejector_out`, `rx_ok_cnt = 4` readback, and immediate `hw_drv_en = 0` / `ejector_out = 0` shutdown when `force_ejector_off = 1` — **`PASS`**.
* **Scope Note:** OOC synthesis and `xsim` do **not** validate physical PCB pinout (`PACKAGE_PIN`), camera `input_delay` timing (`33` unconstrained inputs + `1` output), RS-485 `5 m` signal integrity, or pneumatic valve current switching.
