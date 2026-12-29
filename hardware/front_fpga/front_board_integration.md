# Front FPGA Board-Level Integration Guide (Phase 3.8)

**Top Wrapper Module:** [`front_board_wrapper`](../../rtl/wrappers/front_board_wrapper.v) (instantiates untouched [`front_node_top`](../../rtl/front/front_node_top.v))  
**Provisional XDC:** [front_board_wrapper_provisional.xdc](../../constraints/front_board_wrapper_provisional.xdc)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **PROVISIONAL BOARD INTEGRATION — PACKAGE PINS & `HW-01..HW-09, HW-12` REMAIN `PENDING`**

---

## 1. Purpose & Physical Pin Reduction

`front_node_top.v` exposes **`216` raw port bits** (`161` inputs + `55` outputs) for block-level simulation and bypass testing. `front_board_wrapper.v` consolidates these around an untouched `front_node_top` core plus a single-clock-domain [`spi_reg_slave`](../../rtl/wrappers/spi_reg_slave.v) register bank, reducing external FPGA I/O requirements from **`216` raw bits to `50` user I/O pins**:

| Interface Group | Wrapper Signal(s) | Dir | Pins | Mapping & Hardware Notes |
|---|---|---|---|---|
| **Clock & Reset** | `clk_40m`, `rst_n` | IN | `2` | `40.000 MHz` XO (`≤ ±50 ppm`) into `MRCC`/`SRCC`; active-LOW POR supervisor (`≥ 100 ms`) |
| **Control Pins** | `run_enable_pin`, `ack_enable_pin`, `test_mode_pin` | IN | `3` | Hardware switches/PLC enables; `run_enable_pin` safety-gates `cfg_soft_run_en` even if `cfg_spi_override=1` |
| **Camera Bus (`4-Tap`)** | `pix_data_4tap[31:0]`, `pix_valid`, `cam_line_trig` | IN/OUT | `34` | `32` pixel + `1` `pix_valid` + `1` `EXSYNC` trigger (`PENDING HW-04..HW-07`) |
| **5 m RS-485 Link** | `sync_rs485_txd`, `data_rs485_txd`, `data_rs485_dir`, `data_rs485_rxd` | OUT/IN | `4` | Pair 1 TX (`DE=VCCO` ext) + Pair 2 Half-Duplex (`DE=/RE=data_rs485_dir`, `10 kΩ` pull-up on `RO`) (`PENDING HW-08..09`) |
| **Status LEDs / Flags** | `sync_running`, `link_ok`, `link_fault` | OUT | `3` | Board LEDs + PLC alarm outputs (`link_fault` trips after `8` consecutive ACK/CRC/timeout errors) |
| **Board SPI Bus** | `spi_cs_n`, `spi_sck`, `spi_mosi`, `spi_miso` | IN/OUT | `4` | `SCK ≤ 4 MHz` Mode 0; configures `defect_thresh`, `exp_cnt_cfg` and reads `tx_frame_cnt`, `ack_ok_cnt`, `ack_err_cnt` |
| **Total Wrapper User I/O** | — | — | **`50`** | *(Plus `Bank 0` JTAG `4` + QSPI Flash `6` dedicated config pins)* |

---

## 2. Front Board Integration Architecture (Editable Mermaid)

```mermaid
flowchart LR
    subgraph EXT_FRONT["Front Board Hardware Peripherals (Hardware Specs PENDING)"]
        XO["40 MHz XO + POR rst_n"]
        MCU["Host MCU / PLC<br/>(4-Wire SPI <= 4 MHz)"]
        CAM["Front 4096-px Camera<br/>(4-Tap / CL / LVDS PENDING)"]
        PHY["RS-485 PHYs<br/>Pair 1 SYNC + Pair 2 DATA<br/>(Isolation PENDING HW-08)"]
    end

    subgraph FPGA_F["front_board_wrapper (50 User I/Os)"]
        REGS["spi_reg_slave + Reg Bank<br/>Addr 0x00..0x01 Config<br/>Addr 0x08..0x0B Counters"]
        CORE["Untouched RTL Core:<br/>front_node_top<br/>(ext_* = 0 when binner=1)"]
        XO --> CORE & REGS
        MCU <-->|"spi_cs_n/sck/mosi/miso"| REGS
        REGS -->|"thresh, exp_cnt, ctrl"| CORE
        CORE -->|"tx_frame, ack_ok, ack_err"| REGS
        CAM <-->|"34 Camera Pins"| CORE
        CORE <-->|"4 RS-485 Pins"| PHY
    end
```

---

## 3. Vivado 2025.1 Verification Summary (`front_board_wrapper`)

### Synthesized Result (OOC Benchmark `xc7a50tfgg484-1`, Speed `-1`)
From [phase3_8_vivado_ooc.log](../../reports/phase3_8_vivado_ooc.log) (lines `500–853`, `0` errors, `0` critical warnings):

| Configuration | Slice LUTs | Slice Registers (FFs) | Block RAM Tiles | DSPs | `WNS` (`@ 40 MHz`) | `WHS` |
|---|---|---|---|---|---|---|
| `front_node_top` (Phase 3.7 baseline) | `813` (`2.49%`) | `777` (`1.19%`) | `0` | `0` | `n/a` | `n/a` |
| **`front_board_wrapper`** (+ `spi_reg_slave`) | **`880` (`2.70%`)** | **`846` (`1.30%`)** | **`0`** | **`0`** | **`+18.879 ns`** | **`+0.108 ns`** |
| **Wrapper Overhead** | `+67` LUTs (`+1` `F7`) | `+69` FFs | `0` | `0` | `0` failing paths (`1,630` endpoints) | `0` failing |

### Simulated Result (`Vivado xsim v2025.1.0`)
* Verified in `tb_wrapper_and_spi` ([phase3_8_xsim_exp.log](../../reports/phase3_8_xsim_exp.log)): `24-bit` SPI write/readback (`0x01` $\rightarrow$ `0x0178`), `4-tap` pixel capture (`Ch0` hit), `10 Mbps` Manchester transmission, and `ack_ok_cnt = 4` telemetry readback — **`PASS`**.
* **Scope Note:** OOC synthesis and `xsim` verify RTL resource usage, intra-clock timing (`40 MHz`), and SPI protocol. **Physical board pinout (`PACKAGE_PIN`), `IOSTANDARD`, camera I/O delays (`33` unconstrained inputs + `1` output), and RS-485 `5 m` signal integrity remain unverified pending PCB hardware.**
