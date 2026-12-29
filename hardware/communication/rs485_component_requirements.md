# PHASE 3.5: RS-485 Component Requirements (Provisional — No Final Part Numbers)

**Status:** **PROVISIONAL** — Final component part numbers and BOM selection are deferred until `HW-03` (`VCCO`), `HW-08` (galvanic isolation), and `HW-09` (cable/connector standard) are confirmed.

---

## 1. RS-485 Transceiver Functional Requirements (`SYNC_DIFF` & `DATA_DIFF`)

| Parameter | Minimum Requirement | Recommended Target | Rationale (From `10 Mbps` Manchester RTL) |
|---|---|---|---|
| **Data Rate** | `≥ 10 Mbps` (`20 Mbaud` Manchester transitions) | **`20 – 50 Mbps`** (non-slew-limited) | `50 ns` half-bit width at `40 MHz` (`2` clks); fast edges preserve `[3..5]` decode window |
| **Pulse Skew (`|t_PLH - t_PHL|`)** | `< 10 ns` | **`< 3 – 5 ns`** | Keeps total edge distortion well below `±20 ns` `manchester_dec` limit |
| **Driver Enable / Disable (`t_ZH`, `t_DZ`)** | `< 100 ns` | **`≤ 50 – 70 ns`** | Must settle within `100 ns` (`DE_LEAD/HOLD=4` clks) and release within `150 ns` dead-time |
| **Logic Interface Voltage** | Matched to FPGA `VCCO` (`HW-03`: `PENDING`) | **`3.3V` CMOS** | Eliminates level-shifters if FPGA HR banks use `3.3V` |
| **Receiver Fail-Safe** | True open/short/idle fail-safe (`RO = 1`) | Integrated fail-safe + external bias option | Holds `DATA_DIFF` idle `HIGH` during turnaround and prevents `SYNC_DIFF` false triggers |
| **Bus ESD Rating** | `≥ ±8 kV` contact | `≥ ±15 kV` HBM/IEC 61000-4-2 + external TVS | Industrial pneumatic noise immunity |
| **Galvanic Isolation (`HW-08`)** | **`PENDING`** | `≥ 2.5 kVrms` reinforced if isolated | Required if Front/Rear ground potential difference exceeds `±7 V` |

---

## 2. Passive, Protection & Cable Requirements

1. **Cable Specification (`HW-09`: `PENDING`):**
   * Minimum `2` individually/overall shielded twisted pairs (`100 Ω` Cat5e/Cat6 SF/UTP or `120 Ω` industrial RS-485 twisted pair), `24–26 AWG` stranded copper for `5 m` industrial flexing/routing, characteristic impedance $Z_0 = 100\text{–}120\,\Omega \pm 15\%$, nominal velocity factor `~0.65–0.70 c` (`~4.8–5.2 ns/m`).
2. **Termination Resistors (`R_T`):**
   * Matched to exact cable $Z_0$ (`100 Ω` or `120 Ω`, `1%`, `≥ 0.25 W` thin-film/pulse-rated) across `A` and `B` at each physical bus endpoint (`Front` and `Rear`).
3. **Fail-Safe Biasing Network:**
   * One pull-up resistor (`A` to `VCC_BUS`) and one pull-down resistor (`B` to `GND_BUS`) sized with `R_T/2` to guarantee $V_{AB} \ge +200\text{ mV}$ when both `DE` drivers are tri-stated (e.g., during `250 ns` turnaround and power-up).
4. **Local Logic Pull-Up on `RO`:**
   * `10 kΩ` pull-up on `data_rs485_rxd` (`RO`) to FPGA `VCCO` so `RO` never floats while `data_rs485_dir = 1` (`/RE = 1`).
5. **TVS ESD / EFT Protection:**
   * Ultra-low-capacitance (`≤ 15–30 pF` line-to-line/ground) bidirectional TVS diode arrays rated above RS-485 common-mode range (`-7 V to +12 V` standoff, clamping below transceiver abs-max). High-capacitance TVS diodes (`> 100 pF`) must be avoided to prevent rounding `50 ns` Manchester half-bits.
6. **Isolation Power Supply (`If HW-08 = Isolated`):**
   * Dedicated isolated DC-DC converter (`3.3V -> 3.3V` or `5V -> 5V`, `~1–2 W` per board, `< 10–20 pF` isolation capacitance) with π-filter (`ferrite bead + 10 µF + 100 nF`) feeding `ISO_VCC_485`.
