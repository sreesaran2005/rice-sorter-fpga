# PHASE 3.6: 63-Channel Ejector Protection & Fail-Safe Design (Provisional)

**Status:** **PROVISIONAL** — Component ratings remain **`PENDING`** until `HW-10` (solenoid $V_{SOL}$, $I_{coil}$, $L_{coil}$), `HW-11` (driver topology), and `HW-12` (bulk PSU) are confirmed.

---

## 1. Flyback & Inductive Clamp Protection (`5 ms` Close-Time Critical)

* **Physical Mechanism:** Turning off a solenoid coil of inductance $L_{coil}$ carrying $I_{coil}$ induces $V_L = -L_{coil}\frac{dI}{dt}$. Without a clamp, $V_{DS}$ avalanches/destroys the switch.
* **Why a Plain Flyback Diode Is Risky Here:**
  * A freewheeling diode across the coil clamps $V_L \approx -0.7\text{ V}$, so current decays slowly ($\tau_{decay} \approx \frac{L_{coil} I_{coil}}{0.7\text{ V}}$), holding the valve open **several extra milliseconds** and risking violation of the **`5 ms` closing time** (`DEF_OFF_LINES = 90` = `5.04 ms`).
* **Recommended Fast-Decay Clamping Options:**
  1. **Schottky Diode + Zener/TVS Clamp Across Coil (or Drain-to-Gate Active Zener):** Clamping at $V_{clamp} = V_{SOL} + V_Z$ (e.g., $V_Z \approx V_{SOL}$, keeping peak $V_{DS} < 0.7 \times V_{DS(max)}$) accelerates current decay by $\sim \frac{V_Z}{0.7\text{ V}} \times$ so magnetic flux collapses rapidly inside `< 1–2 ms`.
  2. **Smart Driver Integrated Active Drain Clamp:** Clamps $V_{DS}$ internally at a fixed avalanche-safe level (e.g., `40–60 V` for `24 V` systems), eliminating `63` external clamp diodes/Zeners.

---

## 2. Coil Current Measurement & Short-Circuit / Open-Load Diagnostics

| Protection Scope | Provisional Circuit Mechanism | Response |
|---|---|---|
| **Per-Channel Short-Circuit / Overcurrent** | Smart driver integrated current limit + thermal shutdown (`FAULT#`), **OR** discrete low-side sense resistor (`R_sense`) + comparator latch | Trips faulty channel without collapsing remaining `62` channels; asserts `FAULT#` to PLC/FPGA |
| **Bank-Level Overcurrent & Fault Isolation** | `4` independent power banks (`16+16+16+15`) each protected by a fast-blow fuse or electronic eFuse + high-side INA shunt monitor | A shorted coil or cable harness pinches off only `1` bank (`≤ 16` channels) instead of melting the entire `63`-channel harness |
| **Coil Health / Open-Coil Telemetry (Optional)** | Bank current pulse check during machine self-test (`test_mode = 1` firing 1 channel at a time) | Detects dead/unplugged solenoid coils without requiring `63` ADC channels |

---

## 3. Overtemperature Protection

* **Board-Level Thermal Monitoring:** Place `2–4` NTC thermistors or I2C digital temperature sensors directly between driver banks (`Ch 0..15`, `16..31`, `32..47`, `48..62`) on the driver PCB.
* **Hardware Thermal Trip:** Window comparator on PCB temperature threshold (e.g., `> 85–100 °C`, `PENDING`) pulls `force_ejector_off` HIGH and/or disables `HW_DRV_EN`, protecting coils and MOSFETs even if high defect rates continuously exercise adjacent channels.

---

## 4. Dual-Layer Emergency Stop & Safe Startup Interlock

```mermaid
flowchart LR
    ES["Machine E-Stop / Safety PLC"] -->|"Contact 1 (Hard Power)"| K1["Bulk Contactor Cuts V_SOLENOID"]
    ES -->|"Contact 2 (Logic Kill)"| HW_EN["HW_DRV_EN Gate Kill (All 63 Drivers OFF)"]
    ES -->|"Contact 3 (FPGA Input)"| FOFF["rear_node_top.force_ejector_off (25 ns clear)"]
    PG["Power-Good + FPGA DONE"] --> HW_EN
    TH["Thermal / Bank Fault"] --> FOFF
```

1. **Software/RTL Layer (`25 ns`):** `force_ejector_off = 1` (or `sync_lost_err = 1`) resets `ejector_out[62:0] <= 63'd0` on the next `40 MHz` rising edge.
2. **Hardware Gate Layer (`< 1 µs`):** `HW_DRV_EN = FPGA_DONE & PWR_GOOD & !ESTOP_ACTIVE` disables all `63` driver buffers/optos, while `PUDC_B = 1` and `63× 10 kΩ` pull-downs clamp gates to `0 V` during power-up, configuration, and reset.
3. **Electromechanical Power Layer (`~10–20 ms`):** Safety-rated contactor physically disconnects `V_SOLENOID` from all `4` ejector banks—compliant with industrial safety principles (never rely solely on FPGA logic for E-Stop!).
