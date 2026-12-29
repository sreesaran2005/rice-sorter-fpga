# Xilinx FPGA Device Feasibility Report (Phase 3.7)

**Project:** Rice Sorting Machine FPGA System (`front_node_top` & `rear_node_top`)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) ONLY  
**Vivado Feasibility Log:** [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)  
**Status:** **FEASIBILITY STUDY COMPLETE — NO FINAL PART SELECTED (`HW-01`, `HW-02`, `HW-03` REMAIN `PENDING`)**  

> **Scope & Constraint Discipline:** All utilization, bank counts, pin counts, and `PUDC_B` locations reported below were directly queried from **Xilinx Vivado v2025.1** part databases and **Out-of-Context (OOC)** `synth_design` runs on benchmark device `xc7a50tfgg484-1`. The 14 RTL files under `rtl/` were **not** modified, and `xc7a50tfgg484-1` is used strictly as a feasibility benchmark pending user confirmation of `HW-01`..`HW-03`.

---

## 1. Vivado 2025.1 Measured RTL Resource Utilization (OOC on Benchmark `xc7a50tfgg484-1`)

Out-of-context synthesis was run directly in Vivado `2025.1` (`synth_design -mode out_of_context`) with `0` errors and `0` critical warnings on both synthesis tops:

| Resource / Metric | `front_node_top` (Measured) | `rear_node_top` (Measured) | Why / Architectural Explanation |
|---|---|---|---|
| **Synthesis Result** | `0` Errors, `0` Crit Warnings (`48 s`) | `0` Errors, `0` Crit Warnings (`2 min 09 s`) | Clean RTL elaboration across all common + node files |
| **Slice LUTs** | **`813`** (`2.49%` of `32,600`) | **`12,701`** (`38.96%` of `32,600`) | Rear includes `512:1` 63-bit mux tree (`LUT6=11,296`) for `delay_line` read |
| **F7 / F8 Muxes** | `0` / `0` | **`4,284` F7 / `2,016` F8** | `63 × 512:1` distributed mux tree (`63 × 68 F7` + `63 × 32 F8`) |
| **Slice Registers (FFs)** | **`777`** (`724 FDCE + 53 FDPE`) | **`34,605`** (`32,256 FDRE + 2,298 FDCE + 51 FDPE`) | `ejector_control.v` `delay_line` (`512 × 63 = 32,256` bits) synthesized into `FDRE` registers instead of Block RAM |
| **Block RAM Tiles** | `0` | **`0`** | Sync `rd_addr` combinational/unregistered array pattern + reset loop inferred `FDRE` + `MUXFx` instead of `RAMB18E1` |
| **CARRY4 / DSPs** | `30` `CARRY4` / `0` DSPs | `31` `CARRY4` / `0` DSPs | Counters (`line_period`, `rx/tx` timers, `ejector` 10-bit per-channel timers) |
| **Minimum Global Clocks** | `1` (`clk_40m` @ `40 MHz`) | `1` (`clk_40m` @ `40 MHz`) | `+ 1` `MMCM`/`PLL` & `+ 1` `BUFG` headroom if async `pclk` / `80–160 MHz` camera deserialization (`HW-04`/`HW-06`) is required |

### Crucial Feasibility Discovery (`ejector_control.v` Memory Inference)

In [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log) (lines `1227–1363`), unmodified `rear_node_top` consumes **`34,605` Flip-Flops** and **`12,701` LUTs** because `ejector_control.v`'s `delay_line [0:511]` buffer (`32,256` bits) inferred `32,256` individual `FDRE` FFs plus `6,300` `F7/F8` muxes rather than Block RAM:
* **Immediate consequence for `HW-01`:** Any device with `< 35,000` FFs (specifically **`xc7s25csga324-1`** with only `29,200` FFs) **cannot fit unmodified `rear_node_top`**.
* **Future optimization headroom (Phase 3.8+ if needed, NOT modified now):** Refactoring `delay_line` in `ejector_control.v` into a single synchronous dual-port `512 × 63` Block RAM would eliminate `32,256` `FDRE` FFs and `~11,000` mux LUTs (`< 3,000` FFs and `< 2,000` LUTs, fitting inside `1 × RAMB36` or `2 × RAMB18`). At present, RTL stays frozen (`0` edits).

---

## 2. External Physical Pin Requirements vs. Package I/O Capacity

From the interface audit ([rear_fpga_io_list.md](../hardware/rear_fpga/rear_fpga_io_list.md) and [front_fpga_hardware_architecture.md](../hardware/front_fpga/front_fpga_hardware_architecture.md)):

| Pin Category | Front Node (`front_node_top` Wrapper) | Rear Node (`rear_node_top` Wrapper) | Bank / Voltage Notes (`HW-03` `PENDING`) |
|---|---|---|---|
| **System Clock & Reset** | `2` (`clk_40m` MRCC/SRCC, `rst_n`) | `2` (`clk_40m` MRCC/SRCC, `rst_n`) | Needs dedicated clock-capable MRCC/SRCC pin |
| **5 m RS-485 (`SYNC` + `DATA`)** | `4` (`sync_rs485_txd`, `data_rs485_*`) | `4` (`sync_rs485_rxd`, `data_rs485_*`) | `3.3V` LVCMOS preferred (`HR` bank) |
| **4-Tap Camera (`USE_PIXEL_BINNER=1`)** | `34` (`32` pixel + `pix_valid` + `cam_line_trig`) | `34` (`32` pixel + `pix_valid` + `cam_line_trig`) | Isolated camera bank (`3.3V` / `2.5V` `LVDS_25` / `1.8V` per `HW-04`) |
| **Optional Async Pixel Clock (`pclk`)** | `+1` (`+1` diff pair if `LVDS`/`CL`) | `+1` (`+1` diff pair if `LVDS`/`CL`) | Must land on MRCC/SRCC pin inside camera bank (`HW-07`) |
| **63-Channel Ejectors** | `0` | **`63`** (`ejector_out[62:0]`) | Requires `≥ 63` `HR` I/Os (spans `2` banks of `50` pins max) |
| **E-Stop, Status LEDs, Enables** | `6` (`run_enable`, `ack_enable`, `test_mode`, `sync_running`, `link_ok`, `link_fault`) | `4` (`force_ejector_off`, `sync_running`, `sync_lost_err`, `comm_ok`) | General-purpose `3.3V` `HR` GPIO |
| **Optional Board SPI/UART Ctrl Header** | `4` (register config & telemetry) | `4` (delay/pulse/threshold reg bank) | Replaces `~157` unnecessary raw config/debug pins |
| **Minimum Physical User I/Os Needed** | **`46 – 51` pins** *(or `~17–21` if `LVDS` camera)* | **`107 – 112` pins** *(raw RTL without wrapper = `264` bits!)* | Dedicated `Bank 0` JTAG (`4`) + `Bank 14` QSPI (`4–6`) exist in addition |

> **Critical Pinout Finding (`rear_node_top`):** Raw `rear_node_top.v` declares `264` top-level port bits (`79` inputs + `185` outputs) only because `ext_*` bypass inputs (`112` bits), `merged_defect_lat` (`63` bits), diagnostic counters (`48` bits), and parameter config buses (`39` bits) are exposed for unit/system simulation. **Without a physical register-bank wrapper, `264` ports would exceed every `CSGA324`/`FTG256`/`FGGA484` package (`150–250` I/Os)!** With a board-level register wrapper, Rear requires only **`107–112` user I/O pins**.

---

## 3. Candidate Xilinx 7-Series Device Matrix (Verified Directly via Vivado 2025.1)

All seven candidate devices queried in [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log) feature **100% High-Range (`BT_HIGH_RANGE` / `HR`) I/O banks** supporting `1.2V – 3.3V` `VCCO` natively (no `1.8V`-limited HP bank restriction):

| Candidate Part (`-1` Baseline) | Family & Package | Total User I/Os | Vivado-Verified I/O Banks (`Type:Pins`) | `PUDC_B` Pin | LUTs / FFs / BRAM Tiles / MMCM | Fits `front_node_top` (`813` LUT / `777` FF / `51` IO)? | Fits Unmodified `rear_node_top` (`12.7k` LUT / `34.6k` FF / `112` IO)? | Bank Isolation & Feasibility Verdict |
|---|---|---|---|---|---|---|---|---|
| **`xc7s25csga324-1`** | Spartan-7 `CSGA324` | `150` | `B14(HR:50)`, `B15(HR:50)`, `B34(HR:50)` (`3` banks) | `L15` | `14,600` / `29,200` / `45` / `3` | **YES** (`5.6%` LUT, `2.7%` FF, `34%` I/O) | **FAILS FFs** (`118.5%` FF > `29,200`!) | Front-only candidate; **unsuitable for unmodified Rear** unless `ejector_control` moves to BRAM |
| **`xc7a35tftg256-1`** | Artix-7 `FTG256` | `170` | `B14(HR:50)`, `B15(HR:50)`, `B34(HR:20)`, `B35(HR:50)` (`4` banks) | `L15` | `20,800` / `41,600` / `50` / `5` | **YES** (`3.9%` LUT, `1.9%` FF, `30%` I/O) | **TIGHT** (`61.1%` LUT, `83.2%` FF, `66%` I/O) | `B34` has only `20` pins (cannot hold a `34`-pin `4`-tap camera alone); tight FFs (`83%`) |
| **`xc7s50csga324-1`** | Spartan-7 `CSGA324` | `210` | `B14(HR:50)`, `B15(HR:50)`, `B16(HR:10)`, `B34(HR:50)`, `B35(HR:50)` (`5` banks) | `L15` | `32,600` / `65,200` / `75` / `5` | **YES** (`2.5%` LUT, `1.2%` FF, `24%` I/O) | **YES** (`39.0%` LUT, `53.1%` FF, `53%` I/O) | Strong compact Spartan-7 option (`4` full `50`-pin banks isolate Camera, RS-485, and `63` Ejectors cleanly) |
| **`xc7a35tfgg484-1`** | Artix-7 `FGG484` | `250` | `B14(HR:50)`, `B15(HR:50)`, `B16(HR:50)`, `B34(HR:50)`, `B35(HR:50)` (`5` banks) | `U22` | `20,800` / `41,600` / `50` / `5` | **YES** (`3.9%` LUT, `1.9%` FF, `20%` I/O) | **TIGHT FFs** (`61.1%` LUT, `83.2%` FF, `45%` I/O) | Generous `5×50` I/O banks, but `41.6k` FFs leaves modest headroom unless BRAM refactor is applied |
| **`xc7s50fgga484-1`** | Spartan-7 `FGGA484` | `250` | `B14(HR:50)`, `B15(HR:50)`, `B16(HR:50)`, `B34(HR:50)`, `B35(HR:50)` (`5` banks) | `M19` | `32,600` / `65,200` / `75` / `5` | **YES** (`2.5%` LUT, `1.2%` FF, `20%` I/O) | **YES** (`39.0%` LUT, `53.1%` FF, `45%` I/O) | **Strong Spartan-7 candidate** (`5` full `50`-pin `HR` banks, high logic margin, lower cost/no GTP overhead) |
| **`xc7a50tfgg484-1`** *(OOC Ref)* | Artix-7 `FGG484` | `250` | `B14(HR:50)`, `B15(HR:50)`, `B16(HR:50)`, `B34(HR:50)`, `B35(HR:50)` (`5` banks) | `U22` | `32,600` / `65,200` / `75` / `5` | **YES** (`2.49%` LUT, `1.19%` FF) | **YES** (`38.96%` LUT, `53.08%` FF, `45%` I/O) | **Strong Artix-7 candidate**; identical `FGG484` footprint scales seamlessly from `35T` $\rightarrow$ `50T` $\rightarrow$ `100T` |
| **`xc7a100tfgg484-1`** | Artix-7 `FGG484` | `285` | `B13(HR:35)`, `B14..B35(HR:50 each)` (`6` banks) | `U22` | `63,400` / `126,800` / `135` / `6` | **YES** (`1.3%` LUT, `0.6%` FF, `18%` I/O) | **YES** (`20.0%` LUT, `27.3%` FF, `39%` I/O) | Oversized for current RTL, ideal if `RGB/NIR` color-sorting DSP/BRAM expands significantly (`HW-05`) |

---

## 4. Provisional Multi-Bank Voltage & Clock Compatibility Check

Because `63` ejector outputs exceed any single 7-Series `50`-pin bank (`50 < 63`), the `63` ejectors **must span two `HR` banks** (e.g., `32` channels + `31` channels) while leaving dedicated banks free for differing camera voltages (`HW-03`, `HW-04`):

```mermaid
flowchart TB
    subgraph S50_A50["Provisional 5-Bank HR Partition (e.g., 210 / 250 I/O Packages)"]
        B14["Bank 14 (50 HR pins @ 3.3V)<br/>QSPI Flash (6) + RS-485 (4) + clk_40m MRCC (1) + LEDs/Ctrl/SPI"]
        B34["Bank 34 (50 HR pins @ HW-03 Camera VCCO: 3.3V / 2.5V LVDS_25 / 1.8V)<br/>Camera 34-pin 4-Tap Bus + pclk MRCC + EXSYNC"]
        B15["Bank 15 (50 HR pins @ 3.3V Ejector Driver VCCO)<br/>ejector_out[31:0] (32 ch) + force_ejector_off + spares"]
        B35["Bank 35 (50 HR pins @ 3.3V Ejector Driver VCCO)<br/>ejector_out[62:32] (31 ch) + spare/debug"]
        B0["Dedicated Bank 0 (CFGBVS = 3.3V, PUDC_B -> VCCO_0)<br/>JTAG (4), PROGRAM_B, INIT_B, DONE"]
    end
```

### Key Voltage & Timing Compatibility Notes
1. **`PUDC_B` Pre-Configuration Safety (`Rear FPGA`):** Across all `7` verified parts, `PUDC_B` exists (`L15`, `M19`, or `U22`). Tying `PUDC_B` HIGH (`VCCO_0`) disables internal weak FPGA pull-ups during power-up/reconfiguration so external `10 kΩ` pull-downs reliably hold all `63` ejector drivers **OFF** (`hardware/ejector_driver/63_channel_driver_detailed_analysis.md`).
2. **`40 MHz` Timing Feasibility (`HW-02`):** At `40.000 MHz` (`25.000 ns` period), even the slowest **`-1`** speed grade closes combinatorial paths easily (deepest paths are `16`-bit `crc16_ccitt` bit-serial XOR and `8`-bit pixel threshold comparisons; `delay_line` mux tree runs once per `56 µs` line). Speed grade `-2` is only warranted if `HW-04`/`HW-06` introduces high-speed serialized camera `ISERDESE2` lanes (`≥ 400 Mbps/pair`).
3. **Artix-7 Footprint Compatibility:** `xc7a35tfgg484`, `xc7a50tfgg484`, and `xc7a100tfgg484` share the **`FGG484` pinout family** (`B14/B15/B16/B34/B35` + `PUDC=U22`), offering zero-rework migration if future RGB/NIR sorting (`HW-05`) needs extra LUTs/BRAMs. Similarly, Spartan-7 `xc7s50csga324` (`210` I/Os) / `xc7s50fgga484` (`250` I/Os) provide `2×` headroom for unmodified `rear_node_top` without paying for unused Artix-7 GTP transceivers.

---

## 5. Feasibility Summary & Pending Decisions

1. **Spartan-7 `XC7S25` is NOT feasible** for unmodified `rear_node_top` (`34,605` FFs used > `29,200` FFs available).
2. **`XC7S50` (`CSGA324` / `FGGA484`), `XC7A50T` (`FGG484`), and `XC7A100T` (`FGG484`)** are fully feasible for **both** Front and Rear nodes with comfortable logic, register, BRAM (`0%` currently used, `75–135` tiles free for CDC FIFOs/ILA/RGB expansion), and isolated `HR` I/O bank margins (`210–285` I/Os).
3. Final selection remains **`PENDING`** until the user confirms **`HW-01` (Part/Pkg & SoM vs. custom PCB), `HW-02` (Speed Grade), `HW-03` (`VCCO`), and `HW-04..HW-06` (Camera I/O standard & taps)**.
