# PHASE 3.5: Dual-Pair 5-Metre RS-485 Wiring & Termination Diagram (Provisional)

**Status:** **PROVISIONAL** — Connector type (`HW-09`), exact resistor values (`100 Ω` vs. `120 Ω` matched to cable $Z_0$), and galvanic isolation (`HW-08`) remain **`PENDING`**.

---

## 1. Conceptual Board-to-Board Wiring Diagram (ASCII)

```text
FRONT CAMERA BOARD                                               REAR CAMERA + EJECTOR BOARD
==================                                               ===========================
[Front FPGA: front_node_top]                                     [Rear FPGA: rear_node_top]
  |                                                                ^
  +-- sync_rs485_txd --> [TX1: DE=VCCO]                            | sync_rs485_rxd
  |                      | A1 -------- Pair 1 (SYNC_DIFF) -------> A1 --+
  |                      |             (5 m Twisted Pair)          |    | [RT = 100/120 ohm]
  |                      | B1 -----------------------------------> B1 --+ [RX1: /RE=GND]
  |                      |   [TVS]                         [TVS]   |
  |                                                                |
  +-- data_rs485_txd --> [TX/RX2: DI]                              | data_rs485_txd
  +-- data_rs485_dir --> [DE & /RE]                                | data_rs485_dir
  +-- data_rs485_rxd <-- [RO (+10k PU)]                            | data_rs485_rxd
                         | A2 <--- Pair 2 (DATA_DIFF, 10Mbps) ---> A2 --+
                         |        (5 m Twisted Pair)               |    | [RT = 100/120 ohm]
                         | B2 <----------------------------------> B2 --+ [TX/RX2: DE=/RE=DIR]
                         |  [Fail-Safe Bias + RT + TVS]    [TVS]   |
                         |                                         |
  [ISO_GND / Ref] -------+---- Reference Wire (If Required) -------+---- [ISO_GND / Ref]
  [Front Chassis] ----[RC: 1M || 4.7nF (or Open)]--- Shield ---[Direct Bond]--- [Rear Chassis]
```

---

## 2. Editable Mermaid Wiring Diagram

```mermaid
flowchart LR
    subgraph F_FPGA["Front FPGA (4 DIO Pins)"]
        F1["sync_rs485_txd"]
        F2["data_rs485_txd"]
        F3["data_rs485_dir"]
        F4["data_rs485_rxd (10k PU)"]
    end

    subgraph F_XCVR["Front RS-485 Stage (Isolation PENDING HW-08)"]
        FTX1["SYNC TX (DE=VCC, /RE=VCC)"]
        FTR2["DATA Half-Duplex (DE=/RE=DIR)<br/>+ RT1 (100/120 ohm) + Fail-Safe Bias + TVS"]
        F1 --> FTX1
        F2 --> FTR2
        F3 --> FTR2
        FTR2 --> F4
    end

    subgraph CAB["5 m Shielded Cable (PENDING HW-09)"]
        W1["Pair 1: SYNC_A / SYNC_B"]
        W2["Pair 2: DATA_A / DATA_B"]
        W3["Ref GND/ISO_GND + Overall Shield"]
    end

    subgraph R_XCVR["Rear RS-485 Stage (Isolation PENDING HW-08)"]
        RRX1["SYNC RX (/RE=GND)<br/>+ RT1 (100/120 ohm) + TVS"]
        RTR2["DATA Half-Duplex (DE=/RE=DIR)<br/>+ RT2 (100/120 ohm) + TVS"]
    end

    subgraph R_FPGA["Rear FPGA (4 DIO Pins)"]
        R1["sync_rs485_rxd"]
        R2["data_rs485_txd"]
        R3["data_rs485_dir"]
        R4["data_rs485_rxd (10k PU)"]
    end

    FTX1 -- "A1 / B1" --> W1 -- "A1 / B1" --> RRX1 --> R1
    FTR2 <-- "A2 / B2" --> W2 <-- "A2 / B2" --> RTR2
    R2 --> RTR2
    R3 --> RTR2
    RTR2 --> R4
```

---

## 3. Termination & Fail-Safe Biasing Rules

1. **Both Ends Terminated on `DATA_DIFF`:** Bidirectional half-duplex `10 Mbps` Manchester requires `R_T` (`100 Ω` or `120 Ω`) at **both** Front and Rear transceivers to suppress reflections from either TX direction.
2. **Receiver End Terminated on `SYNC_DIFF`:** Terminated at Rear (`R_T` across `A1/B1`); optional series source damping (`22–33 Ω`) at Front driver if cable length/edges produce overshoot.
3. **Single-Point Fail-Safe Bias:** Place pull-up (`A` to `VCC_BUS`) and pull-down (`B` to `GND_BUS`) at **one** node only (Front) so parallel bias resistance does not over-load the differential drivers (`R_AB >= 54 Ω` TIA/EIA-485 minimum load check required in Phase 3.12).
4. **No Unused Stubs:** Keep PCB trace length between connector, TVS, `R_T`, and transceiver pins `< 15–20 mm` (`<< 0.5 ns` stub delay at `10 Mbps`).
