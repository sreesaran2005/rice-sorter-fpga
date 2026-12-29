# SPI Wrapper & Hardware Safety Audit (Phase 3.9)

**Modules Audited:** [`spi_reg_slave.v`](../../rtl/wrappers/spi_reg_slave.v), [`front_board_wrapper.v`](../../rtl/wrappers/front_board_wrapper.v), [`rear_board_wrapper.v`](../../rtl/wrappers/rear_board_wrapper.v), [`rear_board_wrapper_bram_exp.v`](../../rtl/experimental/rear_board_wrapper_bram_exp.v)  
**Testbench Evidence:** `tb_spi_and_safety_audit` & `tb_wrapper_and_spi` ([phase3_9_simulation.log](../../reports/phase3_9_simulation.log), lines `529–630`)  
**Date:** 2026-12-03

---

## 1. SPI Mode 0 Oversampling & `4 MHz` vs. `40 MHz` Timing Audit (Task 4)

`spi_reg_slave.v` claims support for `SCK ≤ 4 MHz` using `2-FF`/`3-FF` synchronizers clocked at `40 MHz` (`25 ns` period). **Analytical worst-case calculation and `xsim` tests show `4 MHz` has thin/marginal hardware timing margin and exhibits a fast-`CS_N` deassertion race:**

### Analytical Timing Breakdown (`clk_40m = 40 MHz`, `T_clk = 25.0 ns`)

| Parameter / Phase | Delay Through `spi_reg_slave.v` | `@ 4.0 MHz SCK` (`125 ns` Half-Period) | `@ 2.0 MHz SCK` (`250 ns` Half-Period) |
|---|---|---|---|
| **1. `MOSI` Setup Margin at `sck_rising`** | `mosi_sync` (`2` FFs = `25–50 ns`) settles before `sck_rising` (`3` FFs = `50–75 ns` post-edge) | **PASS:** `mosi` holds until next `SCK` fall (`125 ns` later) | **PASS:** `> 200 ns` margin |
| **2. `MISO` Output Update Delay (`SCK` Fall $\rightarrow$ `spi_miso` FF Q)** | `sck_sync[0..2]` edge detect (`50–75 ns`) + registered `spi_miso <= ...` (`+25 ns`) = **`75–100 ns` max internal delay** | Leaves **`25–50 ns`** ideal internal window minus FPGA `T_co` (`~8–10 ns`) & PCB/isolator delay (`~5–15 ns`) = **`~0–37 ns` left** | Leaves **`150–175 ns`** internal $\rightarrow$ **`~125–155 ns`** after `T_co` & PCB |
| **3. Measured `xsim` Setup Time (Zero `T_co`/Board)** | Measured from `spi_miso` edge to next `SCK` rising edge | **`63 ns`** (`+1 ns` phase offset, ideal pins, zero `T_co`) | **`187 ns`** (`PASS` with wide margin) |
| **4. Asymmetric `SCK` Duty Cycle (`45/55%` @ `4 MHz` = `112.5 ns` LOW)** | `112.5 ns - 100 ns - 10 ns T_co` = **`+2.5 ns`** (can fail with jitter!) | **UNSAFE / MARGINAL at `4 MHz`!** | **SAFE:** `225 - 110 = +115 ns` |

### Critical `CS_N` vs. `SCK` Pipeline Skew Finding (Directly Reproduced in `xsim`)

* **RTL Root Cause ([spi_reg_slave.v](../../rtl/wrappers/spi_reg_slave.v) lines `39–44`):**
  * `cs_active = !cs_sync[1]` has **`2-FF` latency** (`25–50 ns`), resetting `bit_cnt <= 0` when `cs_active == 0`.
  * `sck_rising = (sck_sync[2:1] == 2'b01)` has **`3-FF` latency** (`50–75 ns`), firing `reg_we` on `bit_cnt == 23`.
* **Result:** If the SPI Master deasserts `CS_N` (`0 -> 1`) promptly (`< 50 ns`) after the 24th rising `SCK` edge, `cs_active` goes LOW **before** `sck_rising` detects the 24th edge — **silently dropping the register write!**
* **Verified in `xsim` (`tb_spi_and_safety_audit`, line `624`):**
  ```text
  FINDING: Fast CS_N deassertion (10 ns after 24th SCK rise) DROPPED SPI write (read=00a5 instead of 01fe) due to 2-FF cs_sync vs 3-FF sck_sync pipeline skew!
  ```

### Additional SPI Boundary Audit Items
1. **Shared MISO Bus (`spi_miso`):** Drives continuous `1'b0` when `spi_cs_n = 1` instead of tri-state (`Hi-Z`). Safe only for a dedicated point-to-point MCU-to-FPGA SPI link (needs external/IOBUF tri-state gated by `!spi_cs_n` if shared on a multi-slave bus).
2. **Extra Clocks (>24 bits) While `CS_N = 0`:** `bit_cnt[4:0]` is `5` bits (`0..31`), so sending `32+` clocks inside one `CS_N=0` frame wraps `bit_cnt` back to `0` (`32 -> 0` could re-parse garbage). Should saturate or lock `frame_done` after bit `23`.
3. **Invalid Register Access & Reset Defaults (`PASS` in `xsim`):**
   * Unmapped address (`0x3F`) returns `16'h0000` on read; writes to `0x3F` do not disturb adjacent registers.
   * Reset defaults verified exact: `defect_thresh = 0x0064` (`100`), `pulse_on_lines = 125`, `close_guard_lines = 90`, `flight_delay_lines = 0`.
4. **Reset During Active SPI Frame (`PASS` in `xsim`):** Pulling `rst_n = 0` mid-transfer (`10` bits clocked) resets `bit_cnt`, `reg_we`, all config registers (`0x02 -> 0x0000`), and forces `hw_drv_en = 0` / `ejector_out = 0`.

---

## 2. Wrapper Safety & Asynchronous Input Synchronization Audit

### Hardware Driver Enable (`hw_drv_en`) & E-Stop Non-Overridability (`PASS`)
* In [`rear_board_wrapper.v`](../../rtl/wrappers/rear_board_wrapper.v) (`lines 89–95, 153`):
  * During `rst_n = 0`: `hw_drv_en <= 1'b0` unconditionally.
  * During operation: `hw_drv_en <= !(force_ejector_off || cfg_soft_force_off || sync_lost_err)` and core `.force_ejector_off(force_ejector_off || cfg_soft_force_off)`.
  * **Can SPI / Software Override Hardware Safety Shutdown?** **NO.** Verified in `tb_spi_and_safety_audit` Test 6: while `force_ejector_off = 1`, writing `0x0000` (`cfg_soft_force_off = 0`) to register `0x00` had zero effect (`hw_drv_en = 0`, `ejector_out = 0` remained locked OFF).
  * Note on E-stop Response Latency: `force_ejector_off` takes **`1` clock (`25 ns`)** to clear `hw_drv_en` and `ejector_out[62:0]`.

### Asynchronous External Input Synchronization Check

| External Input Pin | Wrapper / Core Module | Synchronized (`≥ 2-FF`)? | Risk & Recommendation |
|---|---|---|---|
| `spi_cs_n`, `spi_sck`, `spi_mosi` | `spi_reg_slave.v` | **YES** (`2–3` FFs) | Align `cs_sync` to `3` FFs (detect `cs_active` cleanly *after* final `sck_rising`!). |
| `sync_rs485_rxd`, `data_rs485_rxd` | `sync_controller.v`, `manchester_dec.v` | **YES** (`2-FF` + glitch filter) | Safe for asynchronous cable arrivals. |
| **`force_ejector_off`** | `rear_board_wrapper.v` & `ejector_control.v` | **NO** (single-stage FF feeding `63` valve FFs + `hw_drv_en`) | **Audit Finding:** An asynchronous mechanical E-stop edge violates setup/hold on `hw_drv_en` and `63` `ch_state` FFs simultaneously (partial-reset skew risk on that 1 cycle, though held cleanly on cycle 2). **Recommendation:** Retain hardware E-stop directly on external driver contactor (`0` FPGA dependence) AND add `2-FF` sync on `force_ejector_off` inside wrapper if used for switch sensing (note: adds `+2` clks = `50 ns` to `25 ns` FPGA turn-off — total `75 ns`, still negligible vs. ms-scale valves!). |
| **`run_enable_pin`, `ack_enable_pin`, `test_mode_pin`** | `front_board_wrapper.v` & `sync_controller.v` | **NO** (sampled directly in `clk_40m` FSMs) | **Audit Finding:** Mechanical toggle/PLC switch transitions lack `2-FF` sync/debounce. **Recommendation:** Add `2-FF` synchronizers in `front_board_wrapper` before feeding `front_node_top`. |
| **`pix_valid`, `pix_data_4tap[31:0]`** | Camera Front-End (`HW-04..07 PENDING`) | **N/A** (assumed synchronous `clk_40m`) | If camera `pclk` is asynchronous to FPGA `clk_40m`, a dual-clock BRAM CDC FIFO is mandatory. |

---

## 3. Summary Audit Verdict on Wrappers & SPI

```mermaid
flowchart TB
    SPI["spi_reg_slave.v<br/>(Oversampled @ 40 MHz)"] --> LIM1["Timing Audit:<br/>4 MHz Marginal (63ns ideal, ~0-37ns real)<br/>RECOMMEND SCK <= 2.0 MHz (187ns!)"]
    SPI --> LIM2["CS_N Skew Bug Proven in xsim:<br/>10 ns CS_N hold dropped write (00a5 != 01fe)<br/>FIX: 3-FF cs_sync + t_CSH >= 100 ns + lock bit_cnt>23"]
    SAFE["Safety Audit (rear_board_wrapper):<br/>hw_drv_en=0 in reset; HW E-Stop & sync_lost CANNOT be overridden by SPI<br/>RECOMMEND: 2-FF sync on mechanical switch inputs (force_off, run/ack/test)"]
```

**Actionable Fix List for Phase 3.10+ Wrapper Hardening:**
1. Limit `spi_sck` to **`≤ 2.0 MHz`** (or shift to DDR/combinational MISO output + aligned `3-FF` `cs_sync` edge detect if `4 MHz` is strictly required).
2. Fix `cs_sync` vs `sck_sync` latency mismatch (`reg_we` must never be suppressed by an earlier `cs_sync` edge than `sck_sync`) and lock `bit_cnt` after `24` bits.
3. Add `2-FF` synchronizers on async board switch pins (`force_ejector_off`, `run_enable_pin`, `ack_enable_pin`, `test_mode_pin`).
