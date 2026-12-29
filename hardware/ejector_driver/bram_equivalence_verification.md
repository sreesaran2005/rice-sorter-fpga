# Experimental 512 × 63-Bit BRAM Equivalence Verification Report (Phase 3.9)

**Golden Reference RTL (Untouched):** [`ejector_control.v`](../../rtl/rear/ejector_control.v), [`rear_node_top.v`](../../rtl/rear/rear_node_top.v), [`rear_board_wrapper.v`](../../rtl/wrappers/rear_board_wrapper.v)  
**Experimental Study RTL:** [`ejector_control_bram_exp.v`](../../rtl/experimental/ejector_control_bram_exp.v), [`rear_node_top_bram_exp.v`](../../rtl/experimental/rear_node_top_bram_exp.v), [`rear_board_wrapper_bram_exp.v`](../../rtl/experimental/rear_board_wrapper_bram_exp.v)  
**Simulation Tool & Log:** Xilinx Vivado Simulator (`xsim v2025.1.0`), [phase3_9_simulation.log](../../reports/phase3_9_simulation.log)  
**Date:** 2026-12-03

---

## 1. Detailed RTL Audit & Structural Comparison (Task 1)

| Check Item | Golden `ejector_control.v` (Untouched) | Experimental `ejector_control_bram_exp.v` | Externally Observable Difference? |
|---|---|---|---|
| **1. Write & Read Addressing** | `wr_ptr` increments `[0..511]` per `decision_valid`; `rd_ptr = wr_ptr - flight_delay_lines`. | Identical `9-bit` `wr_ptr` and `rd_ptr = wr_ptr - flight_delay_lines`. | **None.** Exact 1:1 row addressing (`0..511`). |
| **2. Read Latency & Alignment** | `1`-clock registered pipeline (`decision_valid` at `T` $\rightarrow$ `delayed_vec`/`delayed_valid` valid at `T+1` $\rightarrow$ `ejector_out` updates at `T+2`). | Dedicated `always @(posedge clk)` BRAM outputs `ram_dout` at `T+1`; `bypass_sel` muxes `bypass_data` vs. `ram_dout` combinationally into `delayed_vec` at `T+1`. | **None.** Exact **`1`-clock** latency preserved (`0` cycle drift). |
| **3. Circular Rollover (`511 -> 0`)** | Unsigned `9-bit` `wr_ptr + 1` wraps modulo `512`; two's-complement `wr_ptr - delay` wraps cleanly. | Identical `9-bit` modulo-`512` arithmetic. | **None.** Verified at wraparound `511 -> 0`. |
| **4. Initialization & Reset Behavior** | `initial` loop zeros all `512` rows; async `negedge rst_n` clears `wr_ptr`, `delayed_vec`, `delayed_valid`, `ch_state`, `ejector_out` — **does NOT clear `delay_mem` on mid-run `rst_n`**. | Same `initial` zero loop; async `negedge rst_n` clears `wr_ptr`, `bypass_sel`, `bypass_data`, `delayed_valid`, `ch_state`, `ejector_out`. **Minor internal difference:** `ram_dout` has no async reset (gated off externally by `delayed_valid=0`). **Same caveat:** `delay_mem` retains stale pre-reset entries on mid-run reset. | **None observed** (`ram_dout` gated by `delayed_valid=0`; caveat identical — see Section 3). |
| **5. 63-Bit Data Integrity** | Stores `[62:0]` width across `512` FF rows. | Maps `[62:0]` into `RAMB36E1` (`512 × 72` SDP, `63` bits used, `9` unused). | **None.** All `63` bits verified bit-exact. |
| **6. Simultaneous Read / Write** | When `delay > 0`: `wr_ptr != rd_ptr` (different addresses). When `delay == 0`: bypasses memory output (`decision_63b`). | Same: `delay > 0` hits distinct `PORT A`/`B` addresses (`READ_FIRST`/`WRITE_FIRST` irrelevant); `delay == 0` selects `bypass_data`. **Safe.** | **None.** Safe against same-address RW collision. |
| **7. Flight Delay Accuracy** | `0..511` × `56 µs` (`0` to `28.616 ms`). | Identical (`0..511` lines). | **None.** |
| **8. `STOP` / Drain Behavior** | Autonomous `drain_tick` (`2256` clks then `2240` clks) completes active `V_OPEN` / `V_CLOSE_GUARD`. | Identical `drain_tick` & FSM logic. | **None.** |
| **9–11. Emergency Shutdown, Sync Loss & Pulse ON/OFF** | `force_all_off = force_ejector_off \|\| sync_lost_err` clears `ejector_out` & FSMs immediately on next `posedge clk`; `DEF_ON=125` (`7.00 ms`), `DEF_OFF=90` (`5.04 ms`). | Identical `force_all_off`, `sync_running` gating, and `10-bit` valve counters. | **None.** |
| **12. Mid-Reset Synchronous Write Edge Case** | Inside `if (!rst_n) ... else if (decision_valid)`, `!rst_n` blocks memory write if `rst_n=0` synchronously overlaps `decision_valid=1`. | In `ejector_control_bram_exp.v` line 55 (`always @(posedge clk) if (decision_valid)`), `rst_n` does **not** gate BRAM write enable (`WEA`). If `rst_n=0` occurs synchronously *while* `decision_valid=1`, BRAM would perform one extra write to old `wr_ptr` before reset takes `wr_ptr` low (no impact on clean outputs unless `delay=511` reads that exact slot immediately). | **Minor undefined-corner difference** (`if (rst_n && decision_valid)` recommended if integrated permanently). |

---

## 2. Extended BRAM Equivalence Simulation Results (`tb_ejector_bram_equiv.v`)

Executed in Vivado `xsim v2025.1.0` ([phase3_9_simulation.log](../../reports/phase3_9_simulation.log), lines `486–527`):
* **Total Simulated Span:** `1,712` lines (`41,571` clock cycles = `1,039,275 ns`).
* **Cycle-by-Cycle Golden Check:** Monitored `ejector_out[62:0]`, `ejector_update_pulse`, and `total_fire_count[15:0]` on **every rising clock edge** across idle, reset, active, and recovery states.

| Scenario Tested (`tb_ejector_bram_equiv`) | Expected / Golden Verification Target | Observed Result (`xsim`) |
|---|---|---|
| **1 & 8. Startup idle & Reset during idle** | Outputs `0`, `errs = 0` before any `decision_valid` | **PASS** (`0` mismatches) |
| **2. Min programmable delay (`delay=0` & `delay=1`)** | Exact `0`-line bypass and `1`-line buffered latency on `Ch1`/`Ch62` | **PASS** (`0` mismatches) |
| **3. Walking-1 across all `63` ejector channels** | Every bit `ejector_out[0]`..`ejector_out[62]` fires independently at `delay=2` | **PASS** (`0` mismatches) |
| **4, 5, 7, 14. First/Last addr (`0`/`511`), Rollover (`511->0`), Max delay (`511`), Back-to-back & Checkerboard (`2AAA...`/`5555...`)** | `525` consecutive back-to-back writes + `520` line flush at `delay=511` | **PASS** (`0` mismatches) |
| **6. Consecutive defects (`V_OPEN` coalescing & `V_CLOSE_GUARD`)** | Hit during `V_OPEN` coalesced; hit during `V_CLOSE_GUARD` blocked | **PASS** (`0` mismatches) |
| **7 & 10. All `63` simultaneous ON + `STOP` drain** | `63'h7FFF_FFFF_FFFF_FFFF` fires all `63` outputs, then drains to `0` autonomously when `eject_enable=0` and `decision_valid` stops | **PASS** (`0` mismatches) |
| **11, 12, 13. Emergency `force_all_off`, Sync Loss & Recovery** | Immediate clearing to `0` + clean firing recovery when fault clears | **PASS** (`0` mismatches) |
| **9. Reset during active operation (dirty buffer)** | Both modules reset `total_fire_count -> 0` and read identically from pre-reset ring memory (`stale_audit = 6` hits, `0` diffs) | **PASS equivalence (`errs = 0`)** — *see Section 3* |

**Final Log Banner:** `PASS: tb_ejector_bram_equiv EXTENDED 100% MATCH (lines=1712, pre_rst_fires=138, cyc=41571, stale_audit=6).` (`TB_EXIT_tb_ejector_bram_equiv=0`).

---

## 3. Dual-FPGA BRAM Wrapper End-to-End Integration Result (`tb_dual_fpga_bram_wrapper.v`)

Verified `front_board_wrapper` paired with `rear_board_wrapper_bram_exp` over a `10 Mbps` Manchester RS-485 link (`+80 ppm` clock offset, SPI-configured `flight_delay_lines = 2`):
* Confirmed `Line 0` Front `Ch0` + Rear `Ch62` waited exact `2` BRAM lines before firing simultaneously (`0` premature fires).
* Injected a payload bit flip on Line `4` and verified CRC detection incremented `rx_err_cnt = 1` (`rx_ok_cnt = 5` readable over SPI).
* Asserted `force_ejector_off = 1` and confirmed immediate clearing of `hw_drv_en = 0` and `ejector_out = 0`.
* **Observed Log Banner:** `PASS: tb_dual_fpga_bram_wrapper ALL INTEGRATION TESTS PASSED.` (`374,850 ns`).

---

## 4. Documented Caveats & Undefined / Legacy Behaviors

1. **Pre-Reset Stale Ring-Buffer Data on Mid-Run Reset (Inherited from Golden RTL):**
   * Neither golden `ejector_control.v` nor `ejector_control_bram_exp.v` clears the `512 × 63` storage array when `rst_n` is pulsed mid-run. As directly demonstrated in Scenario 9 (`stale_audit = 6`), if `flight_delay_lines = D > 0` after an un-flushed reset, the first `D` active lines read pre-reset entries from addresses `512 - D .. 511`.
   * *Recommendation for Controlled Integration (Phase 3.10):* Add a `valid_age` startup suppression counter (`if (valid_age < flight_delay_lines) force zero` until `D` post-reset lines have been written) **plus** `if (rst_n && decision_valid)` synchronous BRAM write-enable gating in the controlled integration version.

---

## 5. Equivalence Verification Diagram (Editable Mermaid)

```mermaid
flowchart LR
    STIM["1,712 Lines / 41,571 Clocks<br/>(All 63 ch, Rollover 511->0, Delays 0/1/511,<br/>STOP, Force-Off, Sync-Loss, Mid-Reset)"] --> ORIG["Golden: ejector_control.v<br/>(32,256 FDRE FFs)"]
    STIM --> BRAM["Experimental: ejector_control_bram_exp.v<br/>(1 x RAMB36E1)"]
    ORIG -->|"out, upd, cnt"| CMP{"Cycle-by-Cycle<br/>Bit-Exact Comparator"}
    BRAM -->|"out, upd, cnt"| CMP
    CMP -->|"0 Mismatches"| PASS["PASS: 100% Equivalence Proven<br/>(Minor WE/rst & Shared Stale-Reset Caveats Logged)"]
```
