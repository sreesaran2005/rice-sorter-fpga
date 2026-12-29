# SPI Transaction Write-Drop Correction Report (Phase 3.10)

**Buggy Reference (`Phase 3.8`):** [`spi_reg_slave.v`](../../rtl/wrappers/spi_reg_slave.v)  
**Hardened Implementation (`Phase 3.10`):** [`spi_reg_slave_v2.v`](../../rtl/experimental_p310/spi_reg_slave_v2.v)  
**Verification Log:** [phase3_10_simulation.log](../../reports/phase3_10_simulation.log) (`lines 540–551`)  
**Date:** 2026-12-03

---

## 1. Root Cause Analysis of Phase 3.9 Write-Drop Bug (`01FE` $\rightarrow$ `00A5`)

In legacy `spi_reg_slave.v`, a `10 ns` `CS_N` hold time after the `24`th rising `SCK` edge dropped register write `0x01FE`, leaving register `0x02` at its previous value `0x00A5`:

| Signal / Path | Legacy `spi_reg_slave.v` (Buggy) | Pipeline Race Mechanism |
|---|---|---|
| `cs_sync` / `cs_active` | `cs_active = !cs_sync[1]` (`2` FFs = `25–50 ns`) | Deasserts **1 clock earlier** than `sck_rising` when `CS_N` rises within `≤ 25 ns` after the `24`th `SCK` rising edge |
| `sck_sync` / `sck_rising` | `sck_rising = (sck_sync[2:1] == 2'b01)` (`3` FFs = `50–75 ns`) | On the clock cycle `sck_rising` should capture `bit_cnt == 23` and assert `reg_we <= 1`, `if (!cs_active)` executed FIRST, resetting `bit_cnt <= 0` and aborting the write |

---

## 2. Hardened Architecture (`spi_reg_slave_v2.v`)

Without adding blind synchronizer stages that would harm `MOSI`/`MISO` timing:

1. **Coincident-Edge Safe Termination (`frame_reset = cs_sync[1] && !sck_rising`):**
   * When `SCK` #24 rises and `CS_N` rises `10 ns` later (both captured on the same `clk_40m` cycle), `sck_rising` asserts on `t+2` while `cs_sync[1]` becomes `1`. Gating reset with `!sck_rising` guarantees the final `24`th edge (`reg_we <= 1'b1`) commits on cycle `t+2`, and `frame_reset` clears `bit_cnt <= 0` cleanly on `t+3`.
   * Conversely, at `CS_N` assertion (`1 -> 0`) with `≥ 15 ns` setup before the 1st `SCK` rise, `cs_sync[1]` is already `0` when `sck_rising` fires, preserving clean `bit 23` capture.
2. **Equal `MOSI`/`SCK` Capture Alignment:** `mosi_sync[1]` (`2`-FF) aligns on the exact same `clk_40m` sample instant as `sck_sync[1]` (`sck_rising`).
3. **Frame Overflow Guard (`frame_done`):** Once `bit_cnt == 23` completes, `frame_done <= 1'b1` locks out any trailing noisy `SCK` pulses (`> 24` clocks inside `CS_N = 0`), preventing `5`-bit counter wrap corruption.
4. **Optional Bus Sharing (`spi_miso_oe`):** Exposes `!cs_sync[1]` for future external tri-state `IOBUF` sharing.

```mermaid
sequenceDiagram
    participant M as SPI Master (Mode 0)
    participant S as spi_reg_slave_v2 (40 MHz)
    Note over M,S: CS_N rises 10 ns after 24th SCK rising edge
    M->>S: SCK #24 rises (t=0 ns) + CS_N rises (t=10 ns)
    S->>S: clk edge 1: sck_sync[0]=1, cs_sync[0]=1
    S->>S: clk edge 2: sck_rising=1, cs_sync[1]=1 -> frame_reset=0!
    S->>S: bit_cnt==23 commits reg_we<=1, frame_done<=1
    S->>S: clk edge 3: sck_rising=0, cs_sync[1]=1 -> frame_reset=1 (clean idle)
```

---

## 3. All 10 Task-1 Checklist Verifications (`tb_spi_and_safety_audit` + `tb_wrapper_and_spi`)

| # | Requirement Checked | Verified Conditions & Results (`xsim v2025.1.0`) | Status |
|---|---|---|---|
| 1 | **Min `CS_N` setup time** | `cs_setup = 15 ns` prior to 1st `SCK` edge (`tb_spi_and_safety_audit`, `tb_wrapper_and_spi`) | **PASS** |
| 2 | **Min `CS_N` hold time** | Side-by-side at `10 ns` `CS_N` hold: **legacy=`00a5` (DROPPED), v2=`01fe` (FIXED exact)** | **PASS** |
| 3–4 | **`CS_N` before 1st / after final `SCK`** | Verified at `2 MHz` (`250 ns` half-per) and `4 MHz` (`125 ns` half-per) + `15 ns`/`10 ns` edges | **PASS** |
| 5 | **Back-to-back SPI transactions** | Consecutive writes `0x01 <- 0x0099` (`+10` extra clocks) & `80 ns` later `0x02 <- 0x0123`, read back exact | **PASS** |
| 6 | **Reset during SPI transaction** | `rst_n = 0` after `10` clocked bits safely aborted frame, reset `0x02 -> 0x0000`, dropped `hw_drv_en = 0` | **PASS** |
| 7 | **Invalid register addresses** | Addr `0x3F` read returns `0x0000`; write `0xDEAD` ignored cleanly | **PASS** |
| 8–10 | **`MOSI`/`MISO` align, Mode 0, R/W** | Full `24`-bit `{RW, 0, ADDR[5:0], DATA[15:0]}` config write & telemetry counter reads (`rx_ok_cnt`, `ack_ok_cnt`) verified | **PASS** |
