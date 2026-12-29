# PHASE 3.10 Report: SPI, BRAM Reset & External Safety Hardening

**Project:** Rice Sorting Machine Dual-FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) + Vivado Simulator (`xsim v2025.1.0`) ONLY  
**Date:** 2026-12-03  
**Original Core RTL Status:** **14/14 ORIGINAL `.v` FILES PRESERVED UNTOUCHED** (`02-12-2026 21:29–22:45`)

---

## 1. Subsystem Grades & Final Integration Decision

| Subsystem | Phase 3.10 Grade | Rationale & Measured Evidence |
|---|---|---|
| **A. SPI (`spi_reg_slave_v2`)** | **`PASS`** *(at `≤ 2.0 MHz` provisional limit)* | `cs_sync[1] && !sck_rising` fixed the `10 ns` `CS_N` hold write-drop (`legacy=00a5` dropped $\rightarrow$ `v2=01fe` exact); `2 MHz` verified `187 ns` setup (`85 ns` hw margin); `4 MHz` (`63 ns` ideal) documented as hardware-marginal; physical `T_co`/isolator `MAXDELAY` awaits `HW-01`/`HW-03`. |
| **B. External Safety Inputs (`ext_input_sync`)** | **`PASS`** | `2-FF ASYNC_REG` (`13` Front / `9` Rear FFs verified in Vivado) + asymmetric debounce (`100 ns` E-stop assert, `1 ms` hw / `8`-clk sim release bounce rejection); SPI non-overridable; independent physical NC E-stop contactor/AND-gate architecture defined. |
| **C. BRAM Reset Safety (`ejector_control_bram_v2`)** | **`PASS`** | `rst_n && decision_valid` gates synchronous BRAM writes; `10`-bit `valid_fill_cnt` suppresses `100%` of stale post-reset ring entries (`v2_stale=0` vs. golden `orig_stale=6`), handles first post-reset defect cleanly at `delay=4`, and matches golden `0` mismatches across `28,628` equiv clks. |
| **D. BRAM Resource & Timing** | **`PASS`** *(OOC Verified; P&R deferred to `HW-01..12`)* | Vivado `2025.1` verified **`1 × RAMB36E1`** (`SDP`, `72b`, `DOA_REG=0`), `2,814` LUTs / `1,902` FFs (`core`), `2,918` LUTs / `2,020` FFs (`wrapper`), **`1` clock (`clk_40m`)**, **`WNS = +18.944 ns`** (`0` failing endpoints). OOC is not final hardware P&R closure. |

### Overall Phase 3.10 Decision: **`1. APPROVED FOR CONTROLLED INTEGRATION`**

*The Phase 3.10 hardened modules (`rtl/experimental_p310/`) have resolved every functional, reset, synchronization, and SPI defect flagged in Phase 3.9 and passed `14/14` Vivado `xsim` tests plus Vivado `2025.1` synthesis. They are approved as the **controlled integration candidate baseline** alongside the untouched `14` core RTL files, pending user confirmation of `HW-01` – `HW-12` for final device Place-and-Route.*

---

## 2. Vivado `2025.1` Synthesis Comparison (`Phase 3.9` $\rightarrow$ `Phase 3.10`, `xc7a50tfgg484-1` OOC)

*(All timing values below are OOC post-synthesis estimates — **NOT** final placed-and-routed hardware timing closure.)*

| Design | Slice LUTs | Slice FFs | `RAMB36E1` | `ASYNC_REG` Cells | Clocks | `WNS` (`@ 40 MHz`) | Critical Path |
|---|---|---|---|---|---|---|---|
| **Phase 3.9 Original `rear_node_top`** | `12,748` | `34,589` | `0` | `n/a` | `1` | `+17.528 ns` | `wr_ptr -> delayed_vec` (`7.417 ns`) |
| **Phase 3.9 `rear_board_wrapper_bram_exp`** | `2,764` | `1,989` | `1` | `n/a` | `1` | `+18.944 ns` | `pix_in_ch -> accum_63b` (`5.701 ns`) |
| **Phase 3.10 `front_board_wrapper_v2`** | **`937`** (`2.87%`) | **`904`** (`1.39%`) | `0` | **`13`** | **`1` (`clk_40m`)** | **`+18.879 ns`** | `pix_in_ch -> accum_63b` (`5.766 ns`) |
| **Phase 3.10 `rear_node_top_bram_v2`** | **`2,814`** (`8.63%`) | **`1,902`** (`2.92%`) | **`1`** | `0` | **`1` (`clk_40m`)** | **`+19.184 ns`** | `ch_idx -> accum_63b` (`5.761 ns`) |
| **Phase 3.10 `rear_board_wrapper_bram_v2`** | **`2,918`** (`8.95%`) | **`2,020`** (`3.10%`) | **`1`** | **`9`** | **`1` (`clk_40m`)** | **`+18.944 ns`** | `pix_in_ch -> accum_63b` (`5.701 ns`) |

---

## 3. Full `xsim v2025.1.0` Regression Evidence (`14 / 14 PASS`, `0` Errors)

Observed directly in [phase3_10_simulation.log](../reports/phase3_10_simulation.log):
1. **Original Core Regression (`10 / 10` PASS):** `ALL 10 VIVADO TESTBENCHES COMPLETED.` (`CORE_EXIT_CODE=0`).
2. [`tb_spi_and_safety_audit.v`](../sim_exp/tb_spi_and_safety_audit.v): `10ns CS_N hold -> legacy=00a5 (DROPPED), v2=01fe (FIXED)` + bounce filter + `100 ns` E-stop + SPI non-override — **`PASS`** (`TB_EXIT=0`).
3. [`tb_ejector_bram_equiv.v`](../sim_exp/tb_ejector_bram_equiv.v): `53,570` clks (`28,628` defined equiv + post-reset stale suppression `v2_stale=0` vs. golden `orig_stale=6` + Line `0` `Ch2` fire at `delay=4`) — **`PASS`** (`TB_EXIT=0`).
4. [`tb_wrapper_and_spi.v`](../sim_exp/tb_wrapper_and_spi.v): `front_board_wrapper_v2` + `rear_board_wrapper_bram_v2` `2 MHz` SPI (`10 ns` CS hold) + `4`-tap firing + E-stop — **`PASS`** (`TB_EXIT=0`).
5. [`tb_dual_fpga_bram_wrapper.v`](../sim_exp/tb_dual_fpga_bram_wrapper.v): Full dual-FPGA `10 Mbps` Manchester + `2`-line BRAM delay + CRC error (`rx_ok=5, rx_err=1`) + `64 µs` sync-loss watchdog + recovery + E-stop — **`PASS`** (`TB_EXIT=0`).

---

## 4. Phase 3.10 Deliverables & Hardened RTL Paths

* **Reports:**
  1. [spi_transaction_correction.md](../hardware/ejector_driver/spi_transaction_correction.md)
  2. [external_input_synchronization.md](../hardware/ejector_driver/external_input_synchronization.md)
  3. [bram_reset_safety.md](../hardware/ejector_driver/bram_reset_safety.md)
  4. [updated_spi_timing_analysis.md](../hardware/ejector_driver/updated_spi_timing_analysis.md)
  5. [phase3_10_report.md](phase3_10_report.md)
* **Logs:** [phase3_10_simulation.log](../reports/phase3_10_simulation.log), [phase3_10_vivado_synthesis.log](../reports/phase3_10_vivado_synthesis.log)
* **Hardened Phase 3.10 RTL (`rtl/experimental_p310/`):** [spi_reg_slave_v2.v](../rtl/experimental_p310/spi_reg_slave_v2.v), [ext_input_sync.v](../rtl/experimental_p310/ext_input_sync.v), [ejector_control_bram_v2.v](../rtl/experimental_p310/ejector_control_bram_v2.v), [rear_node_top_bram_v2.v](../rtl/experimental_p310/rear_node_top_bram_v2.v), [front_board_wrapper_v2.v](../rtl/experimental_p310/front_board_wrapper_v2.v), [rear_board_wrapper_bram_v2.v](../rtl/experimental_p310/rear_board_wrapper_bram_v2.v)

**STOP:** Phase 3.10 complete. Original `14` RTL files remain untouched; awaiting user direction for **Phase 3.11 / controlled integration** and confirmation of `HW-01` – `HW-12`.
