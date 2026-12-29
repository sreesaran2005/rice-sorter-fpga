# PHASE 3.5 Verification Report: RS-485 Interface & RTL Audit

**Project:** Rice Sorting Machine FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Simulation Log:** [phase3_5_rs485_sim.log](../reports/phase3_5_rs485_sim.log)

> **Critical Scope Boundary:** Vivado `xsim` verifies **digital RTL protocol, timing-cycle accuracy, CRC-16, Manchester edge recovery, and FSM fault handling** over an ideal behavioral bus model. **Physical RS-485 signal integrity** (eye diagram, reflections, EFT/ESD immunity, transceiver propagation skew, and `5 m` cable attenuation) is **NOT verified by RTL simulation** and requires hardware oscilloscope/BERT testing once `HW-08`/`HW-09` hardware is built.

---

## 1. Task 1: Existing RTL Audit (No RTL Modified)

Inspected `rs485_tx.v`, `rs485_rx.v`, `manchester_enc.v`, `manchester_dec.v`, `crc16_ccitt.v`, `sync_controller.v`, `front_node_top.v`, and `rear_node_top.v`:

| Audit Check | Verified RTL Behavior | Limitations / Mismatches Found |
|---|---|---|
| **1. Data Rate & Manchester Timing** | `40 MHz` (`25 ns`), `HALF_BIT_CLKS=2` (`50 ns`), `BIT_CLKS=4` (`100 ns`) = **`10.000 Mbps`** exact IEEE 802.3 (`1`: `0->1`, `0`: `1->0`). | Total transceiver + isolator + cable edge skew must remain **`< ±20 ns`** so mid-bit edges stay inside `manchester_dec`'s `[3..5]` clock (`75–125 ns`) window. Slow `250 kbps` / `2.5 Mbps` RS-485 PHYs will fail. |
| **2. TX/RX Turnaround Compatibility** | Front `DE_HOLD = 4` clks (`100 ns`); Rear `TURNAROUND_CLKS = 10` (`250 ns`) + `DE_LEAD = 4` (`100 ns`). | Leaves **`~150 ns` (`6` clks)** zero-driver dead-time after Front `DE` drops (`100 ns` hold). Transceiver `t_DZ` disable time must be `< 100 ns` (specify `≤ 50–70 ns`). |
| **3. SYNC & DATA Channels** | `SYNC_DIFF` uses `1` pin/node (`STOP=0`, `ARM=400 ns 1`, `LINE_SYNC=200 ns 0`); `DATA_DIFF` uses `3` pins/node (`TXD`, `RXD`, `DIR=DE=/RE`). | `data_rs485_re_n_int` is left unconnected in `front_node_top.v` / `rear_node_top.v` (`rx_en` gates decoding internally; external `RO` remains active whenever `DIR=0` and needs a `10 kΩ` pull-up). |
| **4. CRC-16 Generation & Checking** | `0x1021` CCITT, `0xFFFF` init, MSB-first; `rs485_rx` feeds `crc16_ccitt` combinationally on `dec_bit_valid` and checks `crc_ok` (`16'h0000`) in `ST_CHECK_CRC`. | `0xFE` preamble is intentionally excluded from CRC; body `Ctrl`..`Exp` (`80..128` bits) is fully covered. |
| **5. ACK/NACK Behavior** | Rear sends `40-bit` (`4.0 µs`) reply (`4'hA` ACK or `4'h5` NACK + echoed `LINE_ID`). Front `MAX_CONSEC_ERR=8` asserts `link_fault`. | No same-line retransmission on NACK (`ack` is diagnostic + fault supervision); on Rear CRC fail, `data_buffer_63b` applies Rear-only fail-safe (`failsafe_front_zero=0`). |
| **6. Timeout & Comm-Loss** | `rs485_rx` `FRAME_TIMEOUT_CK=800` (`20 µs`); `rear_camera_slave` `RX_TIMEOUT_CLKS=1800` (`45 µs`); `front_camera_master` `ACK_TIMEOUT=400` (`10 µs`); `sync_controller` `WATCHDOG_CLKS=2560` (`64 µs`). | If a camera takes `> 39 µs` (`2-tap @ 40 MHz = 51.2 µs`), `10 Mbps` cannot complete same-line without MMCM `20 Mbps` or pipelining. `10 Mbps` target is **preserved** pending `HW-06`. |
| **7. Reset & Recovery** | Async `negedge rst_n` resets all FSMs safely (`DE=0`, `SYNC=0`, `ejector_out=0`). `seen_stop_low` prevents open-circuit `SYNC=1` false arming while allowing recovery on valid `200 ns` `LINE_SYNC` pulses. | None in RTL; external POR voltage supervisor recommended for glitch-free power-up. |
| **8. 5 m / 10 Mbps Support** | RTL handles `100 ppm` async clocks (`tb_manchester`, `tb_rice_sorter_top`) and `16.75 µs` round-trip easily inside `56 µs` (for `≤ 39 µs` pixel capture). | Physical 5 m support requires `≥ 20–50 Mbps` terminated twisted-pair RS-485 hardware (`HW-08`/`HW-09` `PENDING`). |

---

## 2. Task 4: Vivado Simulator (`xsim v2025.1.0`) Verification Results

Executed all 7 RS-485 / sync / controller / system testbenches cleanly (`Exit Code 0`, saved in [phase3_5_rs485_sim.log](../reports/phase3_5_rs485_sim.log)):

| Scenario Requested (Task 4) | Existing Testbench Coverage & Observed Result | Status |
|---|---|---|
| **Normal data transmission** | `tb_rs485_link` (`Fwd exp=0..3`) & `tb_rice_sorter_top` (`Line 0` `4096`-px Front+Rear) | **PASSED** (`xsim`) |
| **Back-to-back frames** | `tb_rs485_link` sends 4 back-to-back forward frames + ACK (`500 ns` spacing) | **PASSED** (`xsim`) |
| **CRC error** | `tb_rs485_link`, `tb_rear_camera_slave` (`NACK 0x5*`), `tb_rice_sorter_top` (`Line 2` blocks Front `Ch10`, keeps Rear `Ch2`) | **PASSED** (`xsim`) |
| **Missing acknowledgement** | `tb_front_camera_master` (`2×` ACK timeout $\rightarrow$ `ack_err_cnt=2`, `link_fault=1`) | **PASSED** (`xsim`) |
| **Communication timeout** | `tb_rs485_link` (`break_wire`), `tb_rear_camera_slave` (`rx_timeout_cnt=1`), `tb_rice_sorter_top` (`Line 3` link break) | **PASSED** (`xsim`) |
| **Synchronization loss** | `tb_sync_controller` (`break_sync=1` $\rightarrow$ `64 µs` watchdog trips `sync_lost_err=1`, `s_running=0`) | **PASSED** (`xsim`) |
| **Recovery after comm failure / STOP** | `tb_rice_sorter_top` verifies `STOP` + recovery restart (`Ch5|Ch6 = 0x60`) and `tb_rs485_link` recovers across frames (`exp=0..3` -> `ACK`); **explicit post-`break_sync` auto-recovery** in `tb_sync_controller` is **not separately pulsed** after watchdog trip | **PARTIAL** (STOP/restart tested; post-watchdog re-lock inspected in RTL only) |
| **Reset during transmission** | Initial POR `rst_n=0` verified in all 7 testbenches; **mid-frame `rst_n` assertion during active Manchester TX** is **not explicitly injected** in existing testbenches | **NOT EXPLICITLY TESTED** (verified via async `negedge rst_n` RTL inspection) |

*(Note: Per Task 1 & Task 4 instructions to preserve existing RTL and use existing testbenches, no RTL or testbench files were altered; both test gaps are transparently flagged above for optional Phase 3.9 regression expansion.)*

---

## 3. Task 7: Phase 3.4 Calculation Verification Summary

1. **`512 × 56 µs` vs. `511 × 56 µs`:** `DELAY_DEPTH = 512`, `flight_delay_lines[8:0]` (`0..511`, `0` = bypass). Max programmable delay is **`511 × 56 µs = 28.616 ms`** (`512 × 56 µs = 28.672 ms` is unreachable by design).
2. **`6 ms` ON vs. `7 ms` RTL:** `DEF_ON_LINES = 125` (`7.000 ms`) adds `+1.000 ms` (`+16.7%`) margin over `6.000 ms` (`~107.1` lines). Adjustable at runtime via `pulse_on_lines = 10'd108` (`6.048 ms`) without modifying RTL.
3. **`5.04 ms` OFF Guard:** `DEF_OFF_LINES = 90` (`90 × 56 µs = 5.040 ms`) is the minimum integer line count meeting `≥ 5.000 ms` (`89 × 56 µs = 4.984 ms` would fall `16 µs` short).

---

## 4. Phase 3.5 Deliverables Index

1. [rs485_architecture.md](../hardware/communication/rs485_architecture.md)
2. [rs485_component_requirements.md](../hardware/communication/rs485_component_requirements.md)
3. [rs485_timing_analysis.md](../hardware/communication/rs485_timing_analysis.md)
4. [rs485_wiring_diagram.md](../hardware/communication/rs485_wiring_diagram.md)
5. [phase3_5_verification_report.md](phase3_5_verification_report.md)
