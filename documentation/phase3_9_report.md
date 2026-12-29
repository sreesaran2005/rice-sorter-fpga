# PHASE 3.9 Report: Experimental BRAM Validation & Controlled Integration

**Project:** Rice Sorting Machine Dual-FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) + Vivado Simulator (`xsim v2025.1.0`) ONLY  
**Date:** 2026-12-03  
**Original Core RTL Status:** **14/14 ORIGINAL `.v` FILES PRESERVED UNTOUCHED** (`02-12-2026 21:29–22:45`)

---

## FINAL INTEGRATION DECISION: **`C. CORRECTION REQUIRED`**

> **Clear Distinction:**
> 1. **Experimental `512 × 63` `RAMB36E1` Storage (`ejector_control_bram_exp.v`):** **PASSED** `100%` cycle-accurate equivalence (`41,571` cycles, `0` mismatches vs. golden `ejector_control.v`), **PASSED** dual-FPGA system simulation (`tb_dual_fpga_bram_wrapper`), and **PASSED** Vivado `2025.1` OOC synthesis (`1 × RAMB36E1`, **`-79.0%` LUTs**, **`-94.5%` FFs**, **`WNS = +19.184 ns`**). Only minor `rst_n` BRAM `WE` gating (`if (rst_n && decision_valid)`) and optional post-reset stale-entry suppression are recommended before permanent merge.
> 2. **Reason Overall Integration Is Classified `C. CORRECTION REQUIRED`:** Our Phase 3.9 **SPI & Safety Audit (`tb_spi_and_safety_audit`)** proved a **functional SPI write-drop defect** (`cs_sync` `2`-FF vs. `sck_sync` `3`-FF skew drops writes on `10 ns` `CS_N` hold), established that **`4 MHz` SCK is marginal (`63 ns` ideal setup before `T_co`/isolator delays; recommend `≤ 2.0 MHz`)**, and flagged **un-synchronized mechanical switch inputs** (`force_ejector_off`, `run_enable_pin`, `ack_enable_pin`, `test_mode_pin`). Furthermore (`B`-class pending gate), final FPGA part (`HW-01`) and P&R hardware timing closure remain `PENDING`.

---

## 1. Consolidated Verification Evidence Matrix

### A. Xilinx Vivado Simulator (`xsim v2025.1.0`) Results ([phase3_9_simulation.log](../reports/phase3_9_simulation.log))

| Test Suite | Scope Verified | Result | Observed Details / Exit Code |
|---|---|---|---|
| **Original Core Suite (`10` TBs)** | `tb_crc16_ccitt`, `tb_manchester`, `tb_rs485_link`, `tb_sync_controller`, `tb_pixel_binner_63ch`, `tb_data_buffer_63b`, `tb_ejector_control`, `tb_front_camera_master`, `tb_rear_camera_slave`, `tb_rice_sorter_top` | **10 / 10 PASS** | `ALL 10 VIVADO TESTBENCHES COMPLETED.`, `CORE_EXIT_CODE=0` |
| **`tb_ejector_bram_equiv` (Extended)** | `15` scenarios: all `63` ch, `0/1/511` delays, `511->0` rollover, coalescing, `STOP`-drain, `force_all_off`, sync loss/recovery, mid-active reset | **PASS** (`0` diffs) | `1,712` lines, `41,571` clks, `pre_rst_fires=138`, `stale_audit=6`, `Exit=0` |
| **`tb_wrapper_and_spi`** | `front_board_wrapper` + `rear_board_wrapper` SPI R/W + `4`-tap OR-merge + E-stop | **PASS** | `rx_ok_cnt=4`, `ack_ok_cnt=4`, `Exit=0` |
| **`tb_spi_and_safety_audit`** | Mode 0 at `2/4 MHz`, invalid regs, mid-SPI reset, HW E-stop lock vs SPI, `10 ns` `CS_N` hold | **SAFETY PASS / `1` SPI FINDING** | `2 MHz`: `187 ns` setup; `4 MHz`: `63 ns` ideal setup; **`10 ns` `CS_N` hold DROPPED SPI write (`00a5 != 01fe`)** |
| **`tb_dual_fpga_bram_wrapper`** | Full Dual-FPGA `front_board_wrapper` + `rear_board_wrapper_bram_exp` (`2`-line BRAM delay, CRC corruption, E-stop) | **PASS** | `rx_ok=5`, `rx_err=1`, `Exit=0` |

### B. Vivado `2025.1` OOC Synthesis Comparison (`xc7a50tfgg484-1`) ([phase3_9_vivado_synthesis.log](../reports/phase3_9_vivado_synthesis.log))

| Design | LUTs | FFs | MUXF7 / F8 | BRAM | `WNS` (`@ 40 MHz`) | Verification Type |
|---|---|---|---|---|---|---|
| **A. `rear_node_top` (Original)** | `12,748` (`39.10%`) | `34,589` (`53.05%`) | `4,088` / `1,628` | `0` | `+17.528 ns` | Synthesized OOC (`0` err) |
| **B. `rear_node_top_bram_exp`** | **`2,678`** (`8.21%`) | **`1,891`** (`2.90%`) | `0` / `0` | **`1 × RAMB36E1`** | **`+19.184 ns`** | Synthesized OOC (`0` err) |
| **C. `rear_board_wrapper_bram_exp`** | **`2,764`** (`8.48%`) | **`1,989`** (`3.05%`) | `15` / `0` | **`1 × RAMB36E1`** | **`+18.944 ns`** | Synthesized OOC (`0` err) |

* **Physical Hardware Verification:** **None.** All timing checks above are OOC (`UNPLACED`); final P&R closure requires confirmed `HW-01`..`HW-12`.

---

## 2. Mandatory Corrections Required Before Controlled Integration (Phase 3.10)

```mermaid
flowchart LR
    F1["1. Fix spi_reg_slave.v CS_N Skew<br/>(Align 3-FF cs_sync + lock bit_cnt > 23)<br/>& Rate-Limit SCK <= 2.0 MHz"] --> G["Phase 3.10 Controlled<br/>Re-Verification"]
    F2["2. Add 2-FF Sync on External Switches<br/>(force_ejector_off, run/ack/test_pin)"] --> G
    F3["3. Harden BRAM Controller<br/>(if (rst_n && decision_valid) WE +<br/>valid_age post-reset stale guard)"] --> G
    F4["4. Confirm HW-01..HW-12 &<br/>Run Full P&R Implementation"] --> G
```

---

## 3. Phase 3.9 Deliverables Index

1. [bram_equivalence_verification.md](../hardware/ejector_driver/bram_equivalence_verification.md)
2. [bram_resource_comparison.md](../hardware/ejector_driver/bram_resource_comparison.md)
3. [bram_timing_analysis.md](../hardware/ejector_driver/bram_timing_analysis.md)
4. [spi_wrapper_safety_audit.md](../hardware/ejector_driver/spi_wrapper_safety_audit.md)
5. [phase3_9_report.md](phase3_9_report.md)
6. [phase3_9_simulation.log](../reports/phase3_9_simulation.log) & [phase3_9_vivado_synthesis.log](../reports/phase3_9_vivado_synthesis.log)

**STOP:** Phase 3.9 complete. Original 14 RTL files remain untouched; awaiting your approval to apply the Phase 3.10 wrapper/BRAM hardening fixes and confirmation of `HW-01` – `HW-12`.
