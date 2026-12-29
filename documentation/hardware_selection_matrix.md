# Hardware Selection Matrix (Phase 3.7 — Decision Framework)

**Project:** Rice Sorting Machine FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **PROVISIONAL ENGINEERING DECISION MATRIX — NO FINAL COMPONENT SELECTION MADE**  

> **Strict Rule:** This matrix separates **Confirmed RTL/System Constraints** from **Suggested Engineering Options**. No final part selection, `.xdc` pin assignment, schematic, or BOM is frozen until the user confirms `HW-01` – `HW-12`.

---

## 1. Xilinx FPGA Selection Matrix (`HW-01`, `HW-02`, `HW-03`)

**Confirmed Requirements:** Must fit `front_node_top` (`813` LUT, `777` FF, `~46–51` user I/O) and unmodified `rear_node_top` (`12,701` LUT, `34,605` FF, `~107–112` user I/O), operate cleanly at `40 MHz` (`-1` minimum), provide `HR` banks supporting `3.3V` + independent camera `VCCO`, and expose `PUDC_B`.

| Option | Target Use | Verified Strengths | Verified Limitations / Trade-Offs | Blocking `HW` Inputs |
|---|---|---|---|---|
| **Option A: Spartan-7 `XC7S50` (`CSGA324` `210` I/O or `FGGA484` `250` I/O)** | Same part for Front & Rear, custom PCB | `32,600` LUT / `65,200` FF fits Rear (`53%` FF) with `4–5` HR banks; lower silicon cost (no unused GTPs) | Cannot migrate pin-compatibly above `XC7S100` in same footprint (`FGGA484` max = `S50`/`S75`/`S100`) | `HW-01`, `HW-02`, `HW-03` |
| **Option B: Artix-7 `XC7A50T` (`FGG484` `250` I/O)** | High-scalability Front & Rear baseline | Identical logic (`32.6k` LUT / `65.2k` FF) + `5 × 50`-pin `HR` banks; **pin-compatible across `35T/50T/75T/100T` `FGG484`** | Higher silicon cost if `GTP` transceivers remain unused (`0%`) | `HW-01`, `HW-02`, `HW-03`, `HW-05` |
| **Option C: Split (`XC7S25` Front / `XC7S50` Rear)** | Cost-minimized Front node | Front uses only `777` FFs (`< 3%` of `XC7S25`) and `~50` I/Os | Two distinct FPGA BOM SKUs & bitstreams/packages to qualify; **`XC7S25` fails unmodified Rear** (`34.6k > 29.2k` FFs) | `HW-01` |
| **Option D: Artix-7 `XC7A100T` (`FGG484` `285` I/O)** | Heavy RGB/NIR DSP/BRAM future-proofing | `63.4k` LUT, `126.8k` FF, `135` BRAM tiles, `6` `HR` banks | Over-provisioned (`27%` FF) for current `8-bit` mono RTL | `HW-01`, `HW-05` |

---

## 2. Camera Interface Selection Matrix (`HW-04`, `HW-05`, `HW-06`, `HW-07`)

**Confirmed Requirements:** `4,096` pixels per `56 µs` line (`73.14 MPix/s` raw continuous rate; `4-tap @ 40 MHz` = `25.6 µs` active burst in current `pixel_binner_63ch.v`).

| Option | Electrical Standard & Hardware | Pros | Cons / Constraints | Blocking `HW` Inputs |
|---|---|---|---|---|
| **Option A: Parallel `4-Tap × 8-Bit` CMOS (`32+2` pins)** | Direct `3.3V`/`2.5V` LVCMOS + `EXSYNC` | Zero external deserializer IC; direct 1:1 RTL match (`25.6 µs`) | High pin count (`34` pins); cable reach `< 0.3 m` | `HW-04`, `HW-05`, `HW-06`, `HW-07` |
| **Option B: Industrial `Camera Link` (`MDR26` + Channel Link IC)** | External Base/Medium `CL` Rx IC (`LVDS -> CMOS`) + `CC1` driver | Standard rugged industrial cable up to several metres; clean `3.3V` CMOS to FPGA | Adds Channel Link Rx IC (`DS90CR288A` class) + `100 Ω` terminations | `HW-04`, `HW-05`, `HW-06`, `HW-07` |
| **Option C: Direct Sensor `LVDS_25` / `Sub-LVDS` + `ISERDESE2`** | `2.5V` (`LVDS_25`) or `1.8V` `HR` bank directly into FPGA | Lowest chip count & very high speed (`2–4` pairs instead of `32` pins) | Requires `MMCM` + dynamic bit-slip calibration RTL & bank locked to `2.5V`/`1.8V` | `HW-03`, `HW-04`, `HW-06` |

---

## 3. RS-485 Transceiver & Isolation Matrix (`HW-08`, `HW-09`)

**Confirmed Requirements:** `5 m` cable, `2` differential pairs (`SYNC_DIFF` unidir + `DATA_DIFF` half-duplex), `10.000 Mbps` IEEE 802.3 Manchester (`50 ns` half-bit), `[3..5]` edge decode window (`< ±20 ns` total distortion), `100 ns` `DE` lead/hold, `250 ns` Rear turnaround.

| Option | Isolation & PHY Rating | Pros | Cons / Constraints | Blocking `HW` Inputs |
|---|---|---|---|---|
| **Option A: Non-Isolated High-Speed `3.3V` RS-485 (`20–50 Mbps`)** | Common star-ground `DGND`; `< 5 ns` skew, `t_DZ ≤ 70 ns` | Lowest cost, lowest latency, zero isolated DC-DC converter | Vulnerable if Front–Rear ground potential difference (`GPD`) exceeds `-7V..+12V` near `63` solenoids | `HW-08`, `HW-09` |
| **Option B: Galvanically Isolated `20–50 Mbps` RS-485 (`≥ 2.5 kVrms`) + Isolated DC-DC** | Isolated digital boundary (`DGND` $\leftrightarrow$ `ISO_GND_485`) + low-$C_{iso}$ DC-DC | Eliminates `5 m` ground loops completely; protects both FPGAs from surge | Higher transceiver cost + needs isolated DC-DC rail `P4`; must verify isolator propagation skew `< 5 ns` | `HW-08`, `HW-09`, `HW-12` |

---

## 4. 63-Channel Ejector Driver & Isolation Matrix (`HW-10`, `HW-11`)

**Confirmed Requirements:** `63` parallel `active-HIGH` outputs (`ejector_out[62:0]`) updated simultaneously every `56 µs` (`4.2 mm` nozzle spacing), `≥ 6 ms` ON (`7.00 ms` default), `≥ 5 ms` OFF guard (`5.04 ms` default), Safe-OFF on `rst_n=0`, `PUDC_B=VCCO_0` + `10 kΩ` pull-downs, hardware E-stop `force_ejector_off`.

| Option | Isolation & Component Strategy | Pros | Cons / Constraints | Blocking `HW` Inputs |
|---|---|---|---|---|
| **Option A: Smart Multi-Channel Protected Low-Side Driver ICs** *(e.g. `8 × 8`-ch protected switches)* | Integrated MOSFET + active Zener flyback + OCP/OTP; optional digital isolator stage | Compact (`~8` ICs for `63` ch); **built-in per-ch short/overtemp protection & fast active clamp** (`5 ms` release) | Shared die thermal limit if `8` adjacent nozzles fire continuously (`HW-11`); voltage/current ceiling must exceed `HW-10` | `HW-03`, `HW-10`, `HW-11` |
| **Option B: Opto-Isolated Gate-Driver + Discrete N-MOSFET Bank** | `63` optocoupler channels + isolated `V_DRV` (`10–12V`) + discrete MOSFETs + Zener+Schottky clamp | **Full `DGND` $\leftrightarrow$ `PGND_SOL` galvanic isolation**; arbitrary high solenoid peak current scaling | Highest BOM (`~300+` parts), largest PCB footprint around `4.2 mm` pitch; needs external OCP | `HW-10`, `HW-11`, `HW-12` |
| **Option C: Direct Logic-Level Low-Side N-MOSFET (+ Optional `3.3V->5V` Buffer)** | `63` discrete N-MOSFETs + `R_g` + `10 kΩ` pull-downs + fast Zener/TVS flyback | Lowest part cost, fast `< 50 ns` switching | Zero galvanic isolation (`PGND_SOL` bounce couples to star ground); impossible at `VCCO = 1.8V` without level shifters | `HW-03`, `HW-10`, `HW-11` |

---

## 5. Solenoid PSU, Flyback & FPGA Configuration Selection Matrix (`HW-01`, `HW-10`, `HW-12`)

| Domain | Option 1 (Baseline Conservative) | Option 2 (Alternative) | Confirmed Constraints / Selection Dependency |
|---|---|---|---|
| **Solenoid Flyback Suppression (`HW-10`)** | **Fast Bidirectional TVS / Zener + Blocking Schottky** (`V_clamp ≈ 1.5–2× V_SOL`) | Plain parallel Schottky freewheeling diode | Plain diode slows magnetic decay (`> 5 ms` violation risk!); **Zener/TVS active clamp mandatory** if valve de-energization `< 5 ms` is tight (`HW-10`) |
| **Solenoid Bulk Bus (`HW-10`, `HW-12`)** | **`24 VDC` Industrial Banked Bus** (`4` fused banks `16+16+16+15`) + bulk caps + E-stop contactor | **`12 VDC` Banked Bus** | `24 VDC` halves $I_{coil}$ and `I^2 R` harness drop for same solenoid power; final choice fixed by pneumatic valve coil rating (`HW-10`) |
| **FPGA Config & Debug (`HW-01`, `HW-03`)** | **Master QSPI NOR Flash (`3.3V` Bank 14) + `14`-pin Xilinx JTAG + `PUDC_B = VCCO_0`** | BPI Flash / JTAG-only (lab prototype) | Master QSPI (`M[2:0] = 3'b001`) provides autonomous industrial power-on boot (`< 200 ms`); JTAG + Vivado ILA enables debug without extra I/O pins |

---

## 6. Interactive Selection Workflow (Editable Mermaid)

```mermaid
flowchart TD
    START["Phase 3.7 Matrix<br/>(All Options Evaluated)"] --> DEC_HW["User Confirms HW-01..HW-12"]
    DEC_HW --> CHK_CAM{"HW-04..07:<br/>Camera I/F?"}
    CHK_CAM -->|"Camera Link / LVDS"| SEL_A50["Prefer XC7A50T / XC7S50<br/>Dedicated Camera Bank VCCO (2.5V/3.3V)"]
    CHK_CAM -->|"Parallel 4-Tap CMOS"| SEL_A50
    DEC_HW --> CHK_ISO{"HW-08:<br/>Separate Gnds?"}
    CHK_ISO -->|"Yes / Industrial EMI"| ISO_485["Select Isolated 20-50 Mbps RS-485 + ISO DC-DC"]
    CHK_ISO -->|"Unified Quiet Star Gnd"| NON_485["Select 3.3V High-Speed RS-485 PHY"]
    DEC_HW --> CHK_VALVE{"HW-10, HW-11:<br/>I_coil & Isolation?"}
    CHK_VALVE -->|"Moderate I_coil + Compact"| SMART["Smart 8-Ch Driver ICs (+/- Digital Isolators)"]
    CHK_VALVE -->|"High Surge I_coil / Max Isolation"| OPTO["Opto-Isolated 12V Gate Driver + Discrete MOSFETs"]
    SEL_A50 & ISO_485 & NON_485 & SMART & OPTO --> P38["Unlock Phase 3.8:<br/>Board Wrapper, Final .xdc Pinout & Schematic"]
```
