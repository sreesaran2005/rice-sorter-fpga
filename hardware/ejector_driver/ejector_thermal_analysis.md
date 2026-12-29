# PHASE 3.6: 63-Channel Ejector Power & Thermal Calculation Templates (Symbolic)

**IMPORTANT NOTICE:** Solenoid coil voltage ($V_{SOL}$), coil DC resistance ($R_{coil}$), coil inductance ($L_{coil}$), steady/peak coil current ($I_{coil}$), and defect duty cycle ($D$) are **`PENDING` (`HW-10`, `HW-12`)**. All engineering sizing equations below are **purely symbolic**. Section 2 provides a clearly marked **illustrative placeholder calculation** only to demonstrate usage once real valve datasheets are supplied.

---

## 1. Symbolic Engineering Equations

### 1.1 Coil & Bulk Power Supply Sizing
* **Single-Coil Steady Current:**
  $$I_{coil} = \frac{V_{SOL} - V_{DS(on)}}{R_{coil}} \approx \frac{V_{SOL}}{R_{coil}}$$
* **Maximum Simultaneous Peak Current ($N_{sim} \le 63$ channels firing simultaneously):**
  $$I_{peak,total} = N_{sim} \cdot I_{coil} \quad (\text{Worst-case all-63 surge: } I_{max,63} = 63 \cdot I_{coil})$$
* **Average Manifold Current & Power Supply Rating (with average per-channel duty cycle $D_{avg} = \frac{T_{ON} \cdot f_{fire}}{1}$ and safety margin factor $k_{margin} \ge 1.25$):**
  $$I_{avg,total} = 63 \cdot I_{coil} \cdot D_{avg}$$
  $$P_{PSU,min} = k_{margin} \cdot V_{SOL} \cdot I_{avg,total} \quad \text{(plus transient surge handling via bulk capacitors for } N_{sim} \text{ for } T_{ON}\text{)}$$
* **Minimum Bulk Capacitance for Droop $\Delta V_{droop}$ Over Pulse $T_{ON}$ (before PSU loop responds over $t_{resp}$):**
  $$C_{bulk,bank} \ge \frac{I_{peak,bank} \cdot t_{resp}}{\Delta V_{droop}}$$

### 1.2 MOSFET / Driver IC Losses & Flyback Energy
* **Per-Channel Conduction Loss (Discrete MOSFET or Smart Driver channel):**
  $$P_{cond,ch} = I_{coil}^2 \cdot R_{DS(on)}(T_j) \cdot D_{ch}$$
* **Per-Channel Switching Loss (at firing frequency $f_{fire}$, max $\le \frac{1}{T_{ON} + T_{OFF}} = \frac{1}{12.04\text{ ms}} \approx 83.1\text{ Hz}$):**
  $$P_{sw,ch} \approx \frac{1}{2} \cdot V_{SOL} \cdot I_{coil} \cdot (t_r + t_f) \cdot f_{fire}$$
  *(Note: Because $f_{fire} \le 83.1\text{ Hz}$ — or $\le 90.9\text{ Hz}$ at `6+5 ms` — switching losses are tiny compared to conduction losses!)*
* **Flyback Inductive Energy per Turn-Off Event & Clamp Dissipation:**
  $$E_{fly,ch} = \frac{1}{2} \cdot L_{coil} \cdot I_{coil}^2$$
  $$P_{clamp,ch} = E_{fly,ch} \cdot f_{fire} \cdot \left(\frac{V_{clamp}}{V_{clamp} - V_{SOL}}\right)$$
* **Multi-Channel Driver IC Package Power Dissipation ($N_{pkg}$ channels per IC, e.g., $N_{pkg} = 8$):**
  $$P_{IC,total} = \sum_{m=1}^{N_{pkg}} \left( P_{cond,m} + P_{sw,m} + P_{clamp,m} \right) + V_{CC} \cdot I_{Q}$$
* **Junction Temperature Verification:**
  $$T_{J} = T_{A,max} + \left( P_{IC,total} \cdot R_{\theta JA} \right) < T_{J,max} \quad (\text{target } \le 110\text{–}125\,^\circ\text{C})$$

### 1.3 Bank Fusing & PCB Copper Sizing
* **Bank Fuse Rating ($N_{bank}$ channels per bank, e.g., $16$ channels):**
  $$I_{fuse,bank} > I_{avg,bank} \times 1.25 \quad \text{and} \quad I_{fuse,bank} < I_{trace,max}$$
  *(Verify fuse $I^2 t$ melting curve does not nuisance-trip during $N_{sim,bank}$ simultaneous `7 ms` pulses).*
* **PCB Copper Width (IPC-2152):** Size bulk `V_SOL` and `PGND_SOL` pours/planes (`≥ 2 oz` copper recommended for `4` banks) for peak bank current $I_{peak,bank}$ with temperature rise $\Delta T_{trace} \le 10\text{–}20\,^\circ\text{C}$.

---

## 2. ILLUSTRATIVE PLACEHOLDER EXAMPLE ONLY *(NOT REAL HARDWARE DATA)*

> **WARNING:** The numbers below (`24 V`, `0.5 A`, `10 mH`, `0.15 Ω`, `10%` duty) are **strictly synthetic placeholders** to demonstrate formula evaluation. Replace all values once `HW-10` is confirmed.

* **Assumed Placeholder Inputs:** $V_{SOL} = 24\text{ V}$, $I_{coil} = 0.5\text{ A}$, $L_{coil} = 10\text{ mH}$, $R_{DS(on)} = 0.15\,\Omega$, $D_{ch} = 10\%$, $f_{fire} = 15\text{ Hz}$, $N_{sim} = 16$ channels max simultaneous, $N_{pkg} = 8$ ch/IC, $R_{\theta JA} = 35\,^\circ\text{C/W}$, $T_{A,max} = 50\,^\circ\text{C}$.
* **Resulting Placeholder Estimates:**
  * $I_{peak,16} = 16 \times 0.5\text{ A} = 8.0\text{ A}$ (worst-case all-63 = $31.5\text{ A}$).
  * $I_{avg,63} = 63 \times 0.5\text{ A} \times 0.10 = 3.15\text{ A}$ ($P_{avg} = 75.6\text{ W}$).
  * $P_{cond,ch} = (0.5)^2 \times 0.15 \times 0.10 = 3.75\text{ mW/ch}$.
  * $E_{fly,ch} = 0.5 \times 0.01 \times (0.5)^2 = 1.25\text{ mJ}$ $\implies$ at $15\text{ Hz}$: $P_{fly} \approx 18.75\text{ mW/ch}$ (or $\sim 37.5\text{ mW}$ in clamp at $V_Z = 24\text{ V}$).
  * 8-ch IC worst-case (`100%` fault duty = `8 × 0.0375 W` = `0.30 W` conduction + clamp): $\Delta T_J \approx 0.30 \times 35 = 10.5\,^\circ\text{C}$ above ambient. *(Note: if real coils draw `1.5–2.0 A` peak-and-hold, losses scale by $I^2$, i.e., `9×–16×` higher!)*
