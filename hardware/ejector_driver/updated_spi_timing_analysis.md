# Updated SPI Clock & Timing Analysis Report (Phase 3.10)

**Module Analyzed:** [`spi_reg_slave_v2.v`](../../rtl/experimental_p310/spi_reg_slave_v2.v) (`clk_40m = 40.000 MHz`, `T_clk = 25.000 ns`)  
**Provisional Maximum SPI Clock:** **`2.000 MHz`** *(hardware delays pending `HW-01`, `HW-03`)*  
**Date:** 2026-12-03

---

## 1. Oversampled Mode-0 Timing Mechanics (`40 MHz` System Clock)

1. **System Sampling Resolution:** Every asynchronous SPI signal (`spi_sck`, `spi_cs_n`, `spi_mosi`) passes into the `clk_40m` domain (`25.000 ns` step), introducing `0..25.0 ns` phase-quantization uncertainty before `sck_sync[0]` registers an edge.
2. **Worst-Case `MISO` Output Path (`SCK` Fall $\rightarrow$ `MISO` Stable at Master Pin):**
   $$t_{\text{MISO,total}} = t_{\text{PCB\_prop,SCK}} + t_{\text{sync,max}} + t_{\text{reg,update}} + t_{\text{CO,FPGA}} + t_{\text{PCB/ISO,MISO}}$$
   * **Internal FPGA RTL component (exact):** `sck_falling` (`sck_sync[2:1] == 2'b10`) fires `2` to `3` `clk_40m` edges (`50–75 ns`) after `SCK` falls; `spi_miso` updates `1` clock later (`75–100 ns` internal FF-Q worst-case).
   * **External physical component (hardware-pending `HW-01`/`HW-03`):** Typical 7-Series LVCMOS `T_co` (`~6–10 ns`) + PCB/digital isolator round-trip (`~5–20 ns` if isolated) adds **`~11–30 ns`**.
   * **Total worst-case `SCK` fall $\rightarrow$ Master `MISO` valid:** **`~86–130 ns`**.

---

## 2. Quantitative Comparison: `2.0 MHz` vs. `4.0 MHz` SCK

Master samples `spi_miso` on the rising `SCK` edge (`T_low` half-period after `SCK` fall). Even accounting for `45/55%` MCU `SCK` duty-cycle distortion (`T_low_min = 0.45 / f_SCK`):

| Parameter | `@ 4.0 MHz SCK` (`250 ns` Period) | `@ 2.0 MHz SCK` (`500 ns` Period — **Baseline Limit**) |
|---|---|---|
| Nominal Half-Period ($T_{low}$) | `125.0 ns` | `250.0 ns` |
| `45%` Duty-Cycle Worst $T_{low,min}$ | `112.5 ns` | **`225.0 ns`** |
| Measured RTL Sim Setup (`tb_spi_and_safety_audit`, zero `T_co`/PCB) | **`63 ns`** (`+1 ns` async offset) | **`187 ns`** |
| Worst-Case Internal RTL Only (`100 ns`) Margin | `12.5 ns` (extremely tight) | **`+125.0 ns`** |
| Hardware Margin (`100 ns` + `30 ns` `T_co`+PCB/ISO + `10 ns` MCU $t_{SU}$) | **`-27.5 ns` (POTENTIAL VIOLATION!)** | **`+85.0 ns` (SAFE PASS!)** |
| **`MOSI` Sample Timing** | Safe (`125 ns` hold vs. `75 ns` capture) | Safe (`250 ns` hold vs. `75 ns` capture) |
| **Engineering Decision** | **NOT GUARANTEED without hardware characterization** | **PROVISIONAL MAX SPI CLOCK = `2.0 MHz`** |

---

## 3. Limitations & Future Hardware Timing Constraints Required (`Phase 3.11+`)

1. **`4 MHz+` Limitation:** Raising `SCK` to `4 MHz` (or beyond) with a `2-FF`/`3-FF` `40 MHz` oversampler violates positive setup margin once `T_co` + isolator/cable propagation + MCU duty distortion are included. If `4–10 MHz` SPI is ever required physically, either an `80–160 MHz` `MMCM` clock must oversample `spi_reg_slave_v2` OR an IOB-registered `SCK`-clocked shift register + Gray/toggle CDC handoff would be needed.
2. **Physical XDC Constraints Required Once `HW-01`/`HW-03` Confirm Package & Isolators:**
   * Current `front_board_wrapper_provisional.xdc` / `rear_board_wrapper_provisional.xdc` apply `set_false_path` to `spi_*` because `2-FF`/`3-FF` synchronizers handle async arrival cleanly at `≤ 2 MHz`.
   * Before PCB signoff, add `MAXDELAY` (`set_max_delay -datapath_only`) on `spi_miso` output (`≤ 10 ns` FPGA pad delay) so Vivado Place-and-Route packs `spi_miso_reg` into the `OLOGIC`/`IOB` flip-flop, bounding $t_{\text{CO,FPGA}}$.
   * Minimum external SPI Master rules documented for MCU firmware: **`f_SCK ≤ 2.0 MHz`**, **`t_CS_setup ≥ 25 ns`**, **`t_CS_hold ≥ 15 ns`**, **`t_CS_high ≥ 75 ns`** between back-to-back transactions.
