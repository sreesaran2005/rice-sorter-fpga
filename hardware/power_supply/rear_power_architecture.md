# PHASE 3.4: Rear System Power & Grounding Architecture (Provisional)

**Subsystem:** Rear FPGA Board, RS-485 Interface, Rear Camera & 63-Channel Ejector Manifold  
**Status:** **PROVISIONAL** — All supply voltages and current ratings remain **`PENDING`** (`HW-01`, `HW-03`, `HW-04`, `HW-08`, `HW-10`, `HW-12`). No regulator ICs or wattage ratings are invented.

---

## 1. Seven Separate Power Domains

| # | Power Domain | Consumers | Nominal Rail | Regulation / Conditioning | Isolation & Status |
|---|---|---|---|---|---|
| `P1` | **FPGA Core (`VCCINT` + `VCCBRAM`)** | Rear Xilinx FPGA logic & `512×63` BRAM | Device-specific (typically `1.0V` on 7-series) | High-efficiency synchronous Buck converter, low ripple (`< ±30 mV`), local MLCC decoupling | Digital `DGND` — **`PENDING HW-01`** |
| `P2` | **FPGA Auxiliary (`VCCAUX`)** | Clock buffers (`BUFG`), I/O pre-drivers, MMCM/PLL | Device-specific (typically `1.8V` on 7-series) | Clean Buck or LDO post-filter | Digital `DGND` — **`PENDING HW-01`** |
| `P3` | **FPGA I/O Banks (`VCCO`)** | Bank-grouped I/Os (RS-485, Camera, Ejectors, Config) | `PENDING HW-03` (`3.3V` HR / `2.5V` / `1.8V`) | Dedicated Buck/LDO per voltage domain; monotonic sequence after `VCCINT`/`VCCAUX` | Digital `DGND` — **`PENDING HW-03`** |
| `P4` | **RS-485 Transceiver Supply** | Pair 1 (`SYNC_DIFF`) & Pair 2 (`DATA_DIFF`) PHYs | `3.3V` (or `5V` transceiver-dependent) | Ferrite-filtered `3.3V`; **or** isolated DC-DC (`ISO_VCC_485`) across isolation barrier | `DGND` or `ISO_GND_485` — **`PENDING HW-08`** |
| `P5` | **Rear Camera Supply** | Rear `4096`-px line-scan camera module & `EXSYNC` buffer | `PENDING HW-04` (commonly `12 VDC` / `24 VDC` / `5 VDC`) | Dedicated LC-filtered buck + reverse-polarity & surge protection | `CAM_GND` bonded to `DGND` at camera connector — **`PENDING HW-04`** |
| `P6` | **Driver Control Supply (`V_DRV`)** | Optocoupler secondary sides / gate driver ICs (`5V`–`12V`) | `PENDING HW-11` | Isolated DC-DC (if opto-isolated) or local `12V`/`5V` gate regulator | `PGND_SOL` (if isolated) or star `GND` — **`PENDING HW-11`** |
| `P7` | **Solenoid Bulk Supply (`V_SOLENOID`)** | `63` pneumatic ejector valve coils (4 banked buses) | `PENDING HW-10` (typically `24 VDC` or `12 VDC`) | Industrial bulk PSU (`PENDING` peak surge current = $N_{max\_simultaneous} \times I_{coil}$), E-stop contactor, per-bank fuses, heavy bulk + ceramic caps | **`PGND_SOL`** (high-current return) — **`PENDING HW-10`, `HW-12`** |

---

## 2. Isolation Boundaries & Grounding Strategy

1. **Solenoid-to-FPGA Isolation Boundary (`PGND_SOL` vs. `DGND`):**
   * Switching `10–63` inductive solenoid coils simultaneously induces tens of amps of `dI/dt` ground bounce.
   * *If Opto-Isolated (`HW-11 = Isolated`):* `DGND` and `PGND_SOL` are completely galvanically separated across the `63`-channel optocoupler / isolated-gate-driver barrier (`≥ 1–2.5 kVrms`), preventing inductive noise from corrupting the `40 MHz` FPGA clock or `pix_data`.
   * *If Non-Isolated (`HW-11 = Common Ground`):* `PGND_SOL` and `DGND` must connect at a **single low-impedance star-ground point** right at the main PSU negative terminal—never daisy-chain solenoid return currents under the FPGA or camera connectors.
2. **5-Metre RS-485 Cable Boundary (`DGND` vs. `ISO_GND_485`):**
   * *If Isolated (`HW-08 = Isolated`):* Isolated RS-485 transceivers + isolated DC-DC convert `DGND` $\leftrightarrow$ `ISO_GND_485`, eliminating any ground loop across the `5 m` chassis span.
   * *Cable Shield (`HW-09`):* Connect cable braided shield to metal chassis earth via direct clamp (or `1 MΩ || 4.7 nF` RC AC-bond) to shunt high-frequency EMI without carrying DC return current.
3. **FPGA Power Sequencing & POR Hold:**
   * Power-good chain (`PG_CORE` $\rightarrow$ `EN_AUX` $\rightarrow$ `EN_VCCO`) feeds the voltage supervisor (`rst_n`), holding the FPGA in reset and all `63` pull-down-protected ejector pins `OFF` until every logic rail is stable.

---

## 3. Editable Power Tree Diagram Source (Mermaid)

```mermaid
flowchart TB
    MAIN_IN["Machine Bulk DC Input<br/>(PENDING HW-12)"] --> ESTOP_SW["Hardware E-Stop Contactor<br/>& Surge/EMI Filter"]
    MAIN_IN --> LOGIC_REG["Pre-Regulator / Buck<br/>(System Logic Bus)"]

    subgraph LOGIC_PWR["Digital & Camera Domains (DGND)"]
        LOGIC_REG --> P1["P1: VCCINT / VCCBRAM (PENDING HW-01)"]
        LOGIC_REG --> P2["P2: VCCAUX (PENDING HW-01)"]
        LOGIC_REG --> P3["P3: VCCO Banks (PENDING HW-03)"]
        LOGIC_REG --> P5["P5: Rear Camera Rail (PENDING HW-04)"]
        P1 & P2 & P3 --> POR["POR Supervisor -> rst_n"]
    end

    subgraph COMM_PWR["5m RS-485 Domain (PENDING HW-08)"]
        P3 -->|"Direct or Isolated DC-DC"| P4["P4: RS-485 Supply (DGND or ISO_GND_485)"]
    end

    subgraph SOL_PWR["High-Current Pneumatic Domain (PGND_SOL)"]
        ESTOP_SW --> P7["P7: V_SOLENOID Bulk Bus (PENDING HW-10, HW-12)<br/>4 Fuse-Protected Banks + Bulk Caps"]
        ESTOP_SW --> P6["P6: Driver Bias V_DRV (PENDING HW-11)"]
    end

    DGND["DGND"] -. "Isolation Barrier OR Star Tie (HW-11)" .- PGND["PGND_SOL"]
```
