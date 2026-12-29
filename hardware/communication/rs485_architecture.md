# PHASE 3.5: Dual-Pair RS-485 Interface Architecture (Provisional)

**System:** Front Camera Master FPGA (`front_node_top`) $\leftrightarrow$ Rear Camera Slave FPGA (`rear_node_top`)  
**Link Spec:** `5 m` Cable | `2` Differential Pairs (`SYNC_DIFF`, `DATA_DIFF`) | `10 Mbps` Manchester | `CRC-16-CCITT`  
**Status:** **PROVISIONAL** — Transceiver part numbers, galvanic isolation choice (`HW-08`), connector/shielding (`HW-09`), and `VCCO` (`HW-03`) remain **`PENDING`**.

---

## 1. Two-Channel Physical RS-485 Architecture

### Channel 1: `SYNC_DIFF` (Unidirectional Front $\rightarrow$ Rear)
* **Purpose:** Real-time hardware synchronization (`STOP`, `ARM`, and `200 ns` `LINE_SYNC` every `56.0 µs`).
* **Front Driver:** `sync_rs485_txd` (`1` FPGA pin) $\rightarrow$ RS-485 Driver (`DE` hard-tied to `VCCO/3.3V`, `/RE` disabled).
* **Rear Receiver:** RS-485 Receiver (`/RE` hard-tied to `GND`, `DE` disabled) $\rightarrow$ `sync_rs485_rxd` (`1` FPGA pin).
* **Fail-Safe & Termination:** Differential termination `R_T = Z0` (`100 Ω` for Cat5e/6 or `120 Ω` for industrial RS-485 cable) at Rear receiver (and source/load termination at Front). External fail-safe pull-up (`A` to `VCC`) / pull-down (`B` to `GND`) pulls open/idle bus to `1`, preventing spurious `LINE_SYNC` pulses while allowing the `64 µs` Rear watchdog (`sync_lost_err`) to detect cable disconnection.

### Channel 2: `DATA_DIFF` (Half-Duplex Bidirectional)
* **Purpose:** Carries `10 Mbps` Manchester-encoded Forward defect frames (`120` bits default = `12.0 µs`) and Reverse ACK/NACK frames (`40` bits = `4.0 µs`).
* **Transceiver Control (`DE=/RE` Merged):** On both Front and Rear nodes, `data_rs485_dir` connects externally to both `DE` (active-HIGH) and `/RE` (active-LOW):
  * `data_rs485_dir = 1`: Driver active (`DI` = `data_rs485_txd`), receiver output `RO` tri-stated (pulled HIGH via weak local pull-up so `data_rs485_rxd` never floats).
  * `data_rs485_dir = 0`: Driver tri-stated, receiver enabled (`RO` $\rightarrow$ `data_rs485_rxd`).
* **Termination & Biasing:** Differential termination `R_T` at **both** ends (`Front` and `Rear`) matching cable `Z0` (`100 Ω` or `120 Ω`), plus single-point fail-safe biasing network keeping differential voltage $V_{AB} > +200\text{ mV}$ (`MARK = 1`) during the `250 ns` half-duplex turnaround.

---

## 2. Common-Mode, Isolation, Grounding & Surge Protection

1. **Common-Mode Voltage (`V_CM`) & Galvanic Isolation (`HW-08`: `PENDING`):**
   * Standard TIA/EIA-485 receivers tolerate `-7 V to +12 V` common-mode voltage. However, high-current solenoid switching (`63` valves) and separate Front/Rear AC-DC supplies across `5 m` can induce ground potential differences (`GPD`) beyond `±7 V`.
   * **Option A (Galvanically Isolated RS-485 — Recommended for Industrial Cabinets):** Isolated RS-485 transceivers + dedicated isolated `3.3V/5V` DC-DC converters (`ISO_VCC_485` / `ISO_GND_485`) across a `≥ 2.5 kVrms` isolation barrier for both `SYNC_DIFF` and `DATA_DIFF`.
   * **Option B (Non-Isolated RS-485):** Standard high-speed `3.3V` RS-485 transceivers if Front and Rear share a unified low-impedance DC star ground (`GPD < ±2 V` verified).
2. **Grounding & Shielding (`HW-09`: `PENDING`):**
   * Use overall braided + foil shielded twisted-pair cable (`STP` / `S/FTP`).
   * Bond shield to chassis earth directly at the Rear cabinet and via AC-coupled RC (`1 MΩ || 4.7 nF` high-voltage ceramic) or direct chassis clamp at the Front cabinet per plant EMC practice, avoiding DC ground loops.
   * Reserve a dedicated signal-return / `ISO_GND` reference wire if non-isolated, or isolated common reference (`ISO_GND`) between Front & Rear transceivers.
3. **ESD & Surge Protection:**
   * Low-capacitance (`≤ 15–30 pF` to preserve `10 Mbps` / `50 ns` half-bit edges!) bidirectional TVS diode arrays on `A` and `B` to local `GND/ISO_GND` + series `2.2–4.7 Ω` pulse-proof current-limiting resistors (if transceiver requires EFT clamping headroom).

---

## 3. Editable Architecture Diagram (Mermaid)

```mermaid
flowchart LR
    subgraph FRONT["Front Camera FPGA (front_node_top)"]
        F_SYNC["sync_controller (Master)<br/>sync_rs485_txd"]
        F_DATA["rs485_tx / rs485_rx<br/>data_rs485_txd / dir / rxd"]
    end

    subgraph F_PHY["Front RS-485 PHY + Protection (Isolation PENDING HW-08)"]
        FTX["RS-485 TX #1 (DE=VCC)"]
        FHD["RS-485 Half-Duplex #2 (DE=/RE=DIR)<br/>+ Fail-Safe Bias + RT1 + TVS"]
        F_SYNC --> FTX
        F_DATA <--> FHD
    end

    subgraph CABLE["5m Shielded Twisted-Pair Cable (Z0 = 100 or 120 ohm)"]
        P1["Pair 1: SYNC_DIFF (A1/B1)<br/>Unidirectional 56us Pulse"]
        P2["Pair 2: DATA_DIFF (A2/B2)<br/>Half-Duplex 10 Mbps Manchester"]
        SH["Shield / Drain (Chassis Bond PENDING HW-09)"]
    end

    subgraph R_PHY["Rear RS-485 PHY + Protection (Isolation PENDING HW-08)"]
        RRX["RS-485 RX #1 (/RE=GND)<br/>+ RT2 + Fail-Safe Bias + TVS"]
        RHD["RS-485 Half-Duplex #2 (DE=/RE=DIR)<br/>+ RT2 + TVS"]
    end

    subgraph REAR["Rear Camera FPGA (rear_node_top)"]
        R_SYNC["sync_controller (Slave)<br/>sync_rs485_rxd"]
        R_DATA["rs485_rx / rs485_tx<br/>data_rs485_rxd / txd / dir"]
        RRX --> R_SYNC
        RHD <--> R_DATA
    end

    FTX -- "A1/B1" --> P1 --> RRX
    FHD <-- "A2/B2" --> P2 <-- "A2/B2" --> RHD
```
