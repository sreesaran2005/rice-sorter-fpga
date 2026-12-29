# External Mechanical Input Synchronization & Independent Hardware Safety Interlock (Phase 3.10)

**Modules Covered:** [`ext_input_sync.v`](../../rtl/experimental_p310/ext_input_sync.v), [`front_board_wrapper_v2.v`](../../rtl/experimental_p310/front_board_wrapper_v2.v), [`rear_board_wrapper_bram_v2.v`](../../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)  
**Vivado Evidence:** [phase3_10_vivado_synthesis.log](../../reports/phase3_10_vivado_synthesis.log) (`ASYNC_REG` & Clock Verification)  
**Date:** 2026-12-03

---

## 1. Asynchronous Input Audit & Synchronizer Architecture (Task 3)

All four mechanical/PLC control pins entering the Front and Rear wrappers operate **asynchronously** to the local `40.000 MHz` crystal oscillator (`clk_40m`, `25.000 ns` period) and exhibit physical contact bounce (`~1–10 ms` typical for industrial switches/relays). Each input is now passed through a dedicated **`(* ASYNC_REG = "TRUE" *)` `2`-stage flip-flop synchronizer + asymmetric debounce filter** (`ext_input_sync.v`):

| External Pin | Node | Async to `clk_40m`? | Reset State (`rst_n=0`) | Assertion Behavior (`0 -> 1`) | Deassertion Behavior (`1 -> 0`) | Total Pipeline Latency (`@ 40 MHz`) |
|---|---|---|---|---|---|---|
| **`force_ejector_off`** | Rear | **YES** (E-stop / PLC interlock) | **`1'b1` (SAFE OFF)** | **FAST (`ASSERT_DEB_CLKS=1`)** — zero debounce delay | **Debounced (`SW_DEB_CLKS=40000` = `1.000 ms`)** prevents release bounce from chattering valves ON | **`4` clks (`100 ns`)** to `hw_drv_en = 0` & `ejector_out = 0`; `1.00 ms` clean release |
| **`run_enable_pin`** | Front | **YES** (Operator run switch) | **`1'b0` (STOP)** | **Debounced (`SW_DEB_CLKS=40000` = `1.000 ms`)** prevents false line start from switch bounce | **FAST (`DEASSERT_DEB_CLKS=1`)** — clean `STOP` command in `~3` clks | `~1.00 ms` on `START`; **`75 ns`** (`3` clks) to assert `STOP` |
| **`ack_enable_pin`** | Front | **YES** (DIP / mode pin) | `1'b1` (`ACK` enabled) | Symmetric `SW_DEB_CLKS` (`1.000 ms`) | Symmetric `SW_DEB_CLKS` (`1.000 ms`) | `~1.00 ms` |
| **`test_mode_pin`** | Front | **YES** (DIP / service pin) | `1'b0` (Normal ops) | Symmetric `SW_DEB_CLKS` (`1.000 ms`) | Symmetric `SW_DEB_CLKS` (`1.000 ms`) | `~1.00 ms` |

### Vivado `2025.1` Synthesis Verification (`ASYNC_REG` & Clock Check)
* **`front_board_wrapper_v2`:** Verified **`13` `ASYNC_REG` cells** (`2×3` for SPI + `2×3` for `run/ack/test` = `13` FFs; `0` missing) and **`1` clock (`clk_40m`)** ([phase3_10_vivado_synthesis.log](../../reports/phase3_10_vivado_synthesis.log), lines `698–702`).
* **`rear_board_wrapper_bram_v2`:** Verified **`9` `ASYNC_REG` cells** (`7` SPI + `2` `u_sync_estop/sync_ff`) and **`1` clock (`clk_40m`)** (`lines 3299–3303`).

---

## 2. Reset, Glitch Immunity & Unsafe State Prevention

1. **Power-Up / Reset Safe Default:** During `rst_n = 0`:
   * `u_sync_estop` forces `force_off_sync = 1'b1` and `hw_drv_en = 1'b0`.
   * Even immediately after `rst_n` rises (`0 -> 1`) with `force_ejector_off = 0`, `hw_drv_en` remains **`0` (OFF)** throughout the full release debounce window (`DEASSERT_DEB_CLKS`), preventing transient power-up bounce from enabling solenoid drivers prematurely.
   * Front `run_enable_pin` resets to `0` (`STOP`) and requires sustained stable `1` before starting `sync_controller`.
2. **SPI Non-Override Proof:** In `rear_board_wrapper_bram_v2`, `hw_drv_en <= !(force_off_sync || cfg_soft_force_off || sync_lost_err)` and `.force_ejector_off(force_off_sync || cfg_soft_force_off)`. Writing `0x0000` over SPI (`cfg_soft_force_off = 0`) **cannot** override `force_off_sync` or `sync_lost_err`.

---

## 3. Dual-Layer Independent Hardware Safety Interlock (Zero Exclusive FPGA Reliance)

**CRITICAL SAFETY RULE:** An FPGA must **never** be the sole barrier keeping `63` high-energy pneumatic valves safe during `clk_40m` loss, bitstream corruption, unconfigured startup (`DONE = 0`), or output latch fault.

```mermaid
flowchart LR
    ESTOP_SW["Hardwired NC Physical E-Stop Switch<br/>& Safety Relay Loop (0 FPGA Dependency)"] -->|"Path 1: Direct Contactor"| PSU_BUS["Main Solenoid Bulk Supply<br/>V_SOLENOID Contactor / Bank Power"]
    ESTOP_SW -->|"Path 2: Hardware AND Gate (HW_ESTOP_OK)"| AND_GATE["Hardware Safety AND Gate"]
    FPGA_EN["Rear FPGA: hw_drv_en<br/>(rst_n & !force_off_sync & !sync_lost_err)"] --> AND_GATE
    AND_GATE -->|"FINAL_DRV_EN"| DRV_STAGE["63-Channel Ejector Driver OE# / Opto Anode Bus"]
    FPGA_OUT["Rear FPGA: ejector_out[62:0]<br/>(PUDC_B=VCCO_0 + 63x 10k Pull-Downs)"] --> DRV_STAGE
```

| Failure Mode | FPGA RTL State | Hardware Protection Layer Guaranteeing Safe-OFF |
|---|---|---|
| **FPGA unconfigured / booting (`DONE=0`)** | Pins tri-stated by `PUDC_B = VCCO_0` | `63× 10 kΩ` pull-downs hold gates/optos OFF; `hw_drv_en` pull-down keeps `FINAL_DRV_EN = 0` |
| **FPGA `40 MHz` XO failure or frozen FSM** | `hw_drv_en` or `ejector_out` stuck `1` | Physical NC E-stop loop opens `V_SOLENOID` contactor **and** hardware AND gate cuts `FINAL_DRV_EN = 0` directly |
| **Normal E-stop press (`force_ejector_off=1`)** | `hw_drv_en = 0` & `ejector_out = 0` in `100 ns` | Simultaneous `100 ns` FPGA logic shutoff **plus** independent hardware contactor / driver disable |
| **5 m RS-485 `SYNC` loss (`> 64 µs`)** | `sync_lost_err = 1` $\rightarrow$ `hw_drv_en = 0` | FPGA clears `ejector_out = 0` and disables `FINAL_DRV_EN` via `hw_drv_en` |
