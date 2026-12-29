# PHASE 3.6: 63-Channel Ejector Driver Topology Comparison (Provisional)

**Status:** **PROVISIONAL — NO FINAL TOPOLOGY SELECTED**  
Selection is deferred until `HW-10` (solenoid voltage & peak/hold current), `HW-11` (isolation requirement), and `HW-03` (FPGA `VCCO`) are confirmed.

---

## 1. Candidate Driver Topologies

### Architecture 1: Opto-Isolated MOSFET Driver
* **Working Principle:** Each of the `63` `ejector_out[i]` (`active-HIGH`) FPGA signals drives a fast optocoupler LED (via current-limiting resistor and buffer) across a `2.5–5 kVrms` galvanic barrier. The optocoupler secondary transistor feeds a local `V_DRV` (`10–12V`) gate driver + N-channel power MOSFET switching the solenoid coil on the low side (`PGND_SOL`).
* **Advantages:** Complete galvanic isolation between inductive `PGND_SOL` return transients and the `40 MHz` FPGA/camera `DGND`; strong gate drive (`10–12V V_GS`) minimizes `R_DS(on)` and eliminates FPGA ground-bounce corruption.
* **Disadvantages:** Highest BOM count (`63` optocoupler channels = e.g. `16×` quad optos), largest PCB area (`~4.2 mm` nozzle pitch fan-out), higher propagation delay (`~0.5–3 µs`, negligible vs. `6 ms` valve time), and requires an isolated secondary `V_DRV` supply.
* **Channel Expansion:** Scales modularly via identical `16`-channel isolated driver daughterboards (`4 × 16` = `64` slots, `63` populated).
* **Thermal Considerations:** MOSFET `I^2 R_DS(on)` loss is very low due to full `10–12V` gate drive; optocoupler LED/collector dissipation is minor (`~10–30 mW/ch`).
* **Protection Features:** Requires external per-channel flyback clamp, pull-downs, and bank fuses (or smart MOSFETs on secondary).
* **Isolation Requirements:** Full `DGND` $\leftrightarrow$ `PGND_SOL` galvanic barrier + isolated `V_DRV` DC-DC.
* **PCB Complexity:** High (isolated split planes, creepage/clearance routing for `63` channels).
* **Suitability for 63 Channels:** **Best for harsh industrial EMI** or when solenoid bulk PSU sits on a noisy/separate ground.

### Architecture 2: Direct MOSFET Low-Side Driver
* **Working Principle:** Each FPGA `ejector_out[i]` pin drives a logic-level N-channel MOSFET gate directly (or through non-inverting `3.3V -> 5V` CMOS buffers) via a series gate resistor `R_g` and external `10 kΩ` pull-down to shared star ground (`DGND` tied to `PGND_SOL` at PSU).
* **Advantages:** Lowest component cost, minimal propagation delay (`< 50 ns`), simplest 2–4 layer PCB routing, compact `4.2 mm` pitch alignment.
* **Disadvantages:** No galvanic isolation—simultaneous switching of `N` coils (`dI/dt`) injects return current noise directly into common ground unless layout uses strict star-grounding and heavy copper planes; `3.3V` logic-level gate drive yields higher `R_DS(on)` than `10V` drive; zero built-in short-circuit or overtemperature protection without added circuitry.
* **Channel Expansion:** Easy `1:1` parallel MOSFET array per channel.
* **Thermal Considerations:** Higher `R_DS(on)` at `V_GS = 3.3V` (or if `VCCO = 1.8V`, impossible without level translation!) increases MOSFET conduction heat; requires larger copper drain pads.
* **Protection Features:** Minimal unless external fuses, TVS/flyback clamps, and shunt/thermal sensors are added.
* **Isolation Requirements:** None (relies on low-impedance single-point star ground).
* **PCB Complexity:** Low–Moderate (must enforce strict separation of high-current `PGND_SOL` return away from `clk_40m` and `pix_data`).
* **Suitability for 63 Channels:** Viable only for **low-current coils** with unified quiet grounding and bank fusing.

### Architecture 3: Smart Multi-Channel Low-Side Driver IC
* **Working Principle:** Multi-channel integrated industrial low-side driver ICs (e.g., `8`-channel or `16`-channel protected power switches with parallel logic inputs compatible with `3.3V` CMOS) accept `ejector_out[62:0]` directly (using e.g. `8 × 8`-channel ICs = `64` channels) and integrate MOSFETs, active drain flyback clamps, current limiting, and thermal shutdown per channel.
* **Advantages:** Built-in **per-channel overcurrent, short-circuit, overtemperature shutdown, and active Zener flyback clamping** (fast `5 ms` valve release without external diodes!); drastic PCB part-count reduction vs. `63` discrete MOSFETs + `63` flybacks + `63` shunts.
* **Disadvantages:** Non-isolated unless paired with digital isolators/optocouplers ahead of the ICs; fixed per-channel current limit & thermal package dissipation (`8` coils sharing one IC package if many adjacent nozzles fire continuously); higher IC unit cost than plain discrete MOSFETs.
* **Channel Expansion:** Clean `8`- or `16`-channel modular blocks (`8 × 8 = 64` channels, `1` spare).
* **Thermal Considerations:** **Critical package clustering risk**—if `8` adjacent nozzles on one `4.2 mm`-pitch chip fire simultaneously at high duty cycle, package $P_{total} = 8 \times I_{coil}^2 R_{DS(on)} D$ heats one die; requires thermal pad vias + copper spreaders.
* **Protection Features:** **Highest integrated protection** (per-channel OCP, OTP, UVLO, ESD, active clamp, optional `FAULT#` flag).
* **Isolation Requirements:** Non-isolated by default; can be combined with multi-channel digital isolators (`63` lines = `16×` quad isolators) if `HW-11` requires isolation.
* **PCB Complexity:** Moderate–Low (far fewer discrete passives; careful thermal copper pours under IC exposed pads).
* **Suitability for 63 Channels:** **Strongest functional candidate** when coil current fits monolithic smart-driver package thermal limits (`PENDING HW-10`).

---

## 2. Side-by-Side Comparison Matrix

| Criterion | 1. Opto-Isolated MOSFET | 2. Direct MOSFET Low-Side | 3. Smart Multi-Channel Driver IC |
|---|---|---|---|
| **Galvanic Isolation** | **Native (`2.5–5 kVrms`)** | None | None (requires digital isolators if needed) |
| **Per-Channel OCP / OTP** | External / None | External / None | **Built-in per channel** |
| **Flyback Clamp** | External Zener+Schottky / TVS | External Zener+Schottky / TVS | **Built-in active clamp (fast close)** |
| **Component Count (`63` ch)** | Very High (`~300+` parts) | High (`~250+` parts) | **Low (`~8–16` ICs + passives)** |
| **PCB Area & Pitch (`4.2 mm`)** | Large | Medium | **Compact (watch thermal density)** |
| **Gate Drive Quality** | Strong (`10–12V V_GS`) | Weak if `3.3V` (`0` if `1.8V`) | Internal optimized charge-pump |
| **Simultaneous `dI/dt` Noise Immunity** | **Excellent** | Fair (needs careful star ground) | Good (slew-controlled edges + star ground) |
| **Cost Estimate** | High | **Lowest** | Medium |

```mermaid
flowchart LR
    RTL["ejector_out[62:0]<br/>(Rear FPGA)"] --> OPT1["Topology 1: Opto + Gate Drv + N-MOSFET<br/>(Max Isolation)"]
    RTL --> OPT2["Topology 2: R_g + Logic N-MOSFET<br/>(Lowest Cost)"]
    RTL --> OPT3["Topology 3: 8x 8-Ch Smart Driver ICs<br/>(Max Protection + Active Clamp)"]
```
