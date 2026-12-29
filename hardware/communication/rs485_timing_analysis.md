# PHASE 3.5: RS-485 Signal Integrity, Timing & Phase 3.4 Calculation Verification

**Status:** All RTL timings below are verified from source code and `xsim`; physical cable/transceiver figures are **theoretical calculations** (no physical oscilloscope/BERT measurements exist yet).

---

## 1. Theoretical `10 Mbps` Manchester Timing & `5 m` Signal Integrity Calculations

### 1.1 Fundamental Bit & Frame Timing (Verified from RTL)
* **FPGA Clock:** $f_{clk} = 40.000\text{ MHz} \implies T_{clk} = 25.000\text{ ns}$.
* **Line Interval:** `LINE_PERIOD_CLKS = 2240` $\implies 2240 \times 25\text{ ns} = \mathbf{56.000\,\mu\text{s}}$.
* **Manchester Bit Rate (`HALF_BIT_CLKS = 2`):**
  * Half-bit period: $T_{half} = 2 \times 25\text{ ns} = \mathbf{50.000\text{ ns}}$ (`20 Mbaud` chip rate, `10 MHz` fundamental square wave on `0xFE` preamble).
  * Full-bit period: $T_{bit} = 4 \times 25\text{ ns} = \mathbf{100.000\text{ ns}}$ (**`10.000 Mbps`**).
* **Forward Frame Time (`EXP_CNT = 2'b01`, `16b` expansion):**
  * Bits: `8` (`0xFE`) + `8` (`Ctrl`) + `8` (`LineID`) + `64` (`Defect`) + `16` (`Exp`) + `16` (`CRC16`) = **`120 bits`** (`12.000 µs`).
  * With `DE_LEAD = 4` clks (`100 ns`) + `DE_HOLD = 4` clks (`100 ns`) + `2` clks FSM transition (`50 ns`): **`12.25 µs`** (`10.65 µs` at `0` exp; `15.45 µs` at `48` exp).
* **Turnaround + Reverse ACK (`40` bits):**
  * Rear turnaround (`TURNAROUND_CLKS = 10`): `250 ns` (`Rear` waits after `rx_valid`, leaving **`~150 ns`** zero-driver dead-time after Front `DE` drops at `+100 ns`).
  * ACK frame (`8` `0xFE` + `8` `AckStatus` + `8` `EchoLineID` + `16` `CRC16` = `40` bits): `4.000 µs` + `0.25 µs` `DE` guards = **`4.25 µs`**.
* **Total Round-Trip Link Time:** $12.25 + 0.25 + 4.25 = \mathbf{16.75\,\mu\text{s}}$ (`29.9%` of `56 µs` interval). Combined with provisional `4-tap` capture (`25.60 µs`), total = **`42.35 µs`**, leaving **`13.25 µs`** before the `55.60 µs` (`clk 2224`) simultaneous latch!

### 1.2 Theoretical `5 m` Cable Propagation & Reflection Analysis *(Theoretical — Pending Physical Measurement)*
* **Propagation Delay ($t_{prop}$):** On twisted-pair copper (`~0.66 c` $\approx 5.0\text{ ns/m}$):
  $$t_{prop}(5\text{ m}) \approx 5\text{ m} \times 5.0\text{ ns/m} = \mathbf{25\text{ ns}}\text{ (one-way)}, \quad \mathbf{50\text{ ns}}\text{ (round-trip)}$$
* **Transmission-Line Reflection Criterion:**
  * A `10 Mbps` Manchester half-bit (`50 ns`) uses fast RS-485 transceivers with edge rise/fall times $t_r \approx 3\text{–}10\text{ ns}$.
  * Electrical length criterion: $2 \cdot t_{prop} = 50\text{ ns} \gg t_r$, so the `5 m` cable **behaves as a distributed transmission line**, NOT a lumped wire!
  * **Risk if Unterminated:** Without `100/120 Ω` end termination, open-end reflections ($\Gamma \approx +1$) bounce every `50 ns` (exact half-bit period!), causing severe inter-symbol interference (ISI) and false edges inside `manchester_dec`. Proper end termination ($\Gamma \approx 0$) suppresses reflections.
* **Sampling & Skew Margin (`manchester_dec`):**
  * `manchester_dec` samples at `40 MHz` (`±12.5 ns` async quantization) and expects mid-bit edges inside `[3..5]` clocks (`75..125 ns`, i.e., `100 ± 25 ns`).
  * `100 ppm` relative oscillator drift over `1` bit (`100 ns`) = `0.01 ns` (reset every bit by mid-bit re-sync!).
  * **Allowable Physical Distortion Budget:** Total transceiver pulse skew + isolator skew + cable ISI must stay **`< ±20 ns`** (`±12.5 ns` quantization + `±20 ns` < `±32.5 ns` edge margin). Using `20–50 Mbps` transceivers (`< 5 ns` skew) keeps theoretical margin high; **must be verified on oscilloscope eye diagram once hardware (`HW-08`/`HW-09`) is built**.

---

## 2. Verification of Phase 3.4 Ejector Calculations (Task 7 Audit)

| Check | Original Requirement / Phase 3.4 Claim | Exact RTL Reality (`ejector_control.v`) | Discrepancy / Engineering Assessment |
|---|---|---|---|
| **1. `512 × 56 µs` Delay** | Phase 3.4 doc stated `512 × 63` memory gives `0..28.616 ms` (`511 × 56 µs`) | `DELAY_DEPTH = 512`, `flight_delay_lines[8:0]` (`0..511`). When `flight_delay_lines == 0`, BRAM is bypassed (`0 µs`). Max selectable value is **`511`** $\implies 511 \times 56\,\mu\text{s} = \mathbf{28.616\text{ ms}}$ (`512 × 56 µs = 28.672 ms` is unreachable). | **Exact match to `28.616 ms`**; `512` is physical BRAM depth, `511` (`28.616 ms`) is max programmable delay. |
| **2. `6 ms` ON vs. `7 ms` RTL** | Problem statement specifies valve open time **~`6 ms`** (`6000 / 56 = 107.14` lines; `108 × 56 µs = 6.048 ms`) | RTL parameter `DEF_ON_LINES = 125` $\implies 125 \times 56\,\mu\text{s} = \mathbf{7.000\text{ ms}}$ (`+1.000 ms` / `+16.7%` longer than `6.000 ms`). | **Intentional +1 ms margin (reported discrepancy):** Ensures `6 ms` mechanical stroke completes + `~1 ms` full-open air blast. If strict `6.05 ms` is desired to save air, drive runtime input `pulse_on_lines = 10'd108` (`6.048 ms`) with **no RTL change needed**. |
| **3. `5.04 ms` OFF Guard** | Problem statement specifies valve close time **~`5 ms`** (`5000 / 56 = 89.29` lines) | RTL parameter `DEF_OFF_LINES = 90` $\implies 90 \times 56\,\mu\text{s} = \mathbf{5.040\text{ ms}}$ (`89` lines = `4.984 ms` would fall `16 µs` short). | **Meets requirement cleanly:** `90` lines (`5.040 ms`) is the minimum integer line count $\ge 5.000\text{ ms}$ (`+40 µs` margin). |
