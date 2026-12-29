# PHASE 3.8 Integration Report: Front & Rear Board-Level Integration

**Project:** Rice Sorting Machine Dual-FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`, Build `6140274`) + Vivado Simulator (`xsim v2025.1.0`) ONLY  
**Date:** 2026-12-03  
**Status:** **PHASE 3.8 COMPLETE — AWAITING USER APPROVAL BEFORE PHASE 3.9 / FINAL HARDWARE LOCK**

---

## 1. Executive Summary & Verification Evidence Boundaries

Phase 3.8 completed board-level integration modeling around the untouched `14` core RTL files (`front_node_top.v`, `rear_node_top.v`, `ejector_control.v`, etc.), reconciled every RTL port bit across Phases 3.3–3.7, validated a `1 × RAMB36E1` optimization study (`-94.3%` FFs / `-78.0%` LUTs), re-audited candidate Xilinx 7-Series devices using Vivado `2025.1`, and created provisional XDC templates without inventing any physical pin assignments.

### Strict Evidence Classification

| Verification Layer | What Was Executed & Observed | Verification Log |
|---|---|---|
| **Simulated (Vivado `xsim v2025.1.0`)** | 1. All **`10`** core RTL testbenches re-run cleanly (**`10` PASS, `0` FAIL**, exit code `0`).<br>2. **`tb_ejector_bram_equiv`** (`23,691` clks: `0` mismatches between FF & BRAM ejector).<br>3. **`tb_wrapper_and_spi`** (`front_board_wrapper` + `rear_board_wrapper` SPI R/W + `4`-tap end-to-end fire + `hw_drv_en` E-stop). | [phase3_8_core_sims.log](../reports/phase3_8_core_sims.log)<br>[phase3_8_xsim_exp.log](../reports/phase3_8_xsim_exp.log) |
| **Synthesized (Vivado `2025.1` OOC)** | **`5`** Out-of-Context synthesis runs (`FRONT_WRAPPER_A50T`, `REAR_WRAPPER_FF_A50T`, `REAR_RAW_BRAM_A50T`, `REAR_WRAPPER_BRAM_A50T`, `REAR_WRAPPER_BRAM_S50`) completed with **`0` errors, `0` critical warnings, `+17.6` to `+19.2 ns` `WNS` @ `40 MHz`**. | [phase3_8_vivado_ooc.log](../reports/phase3_8_vivado_ooc.log) |
| **Physically Verified (Hardware)** | **NONE.** No final FPGA bitstream, PCB layout, camera timing signoff (`33` inputs + `1` output unconstrained `PENDING HW-04..07`), or `5 m` RS-485 hardware loopback has been physically run. | Blocked pending `HW-01` – `HW-12` user confirmation |

---

## 2. Candidate FPGA Device Re-Check (Task 4 — No Final Device Selected)

Device capacities queried directly from **Vivado 2025.1** ([phase3_8_vivado_ooc.log](../reports/phase3_8_vivado_ooc.log) & [phase3_7_vivado_feasibility.log](../reports/phase3_7_vivado_feasibility.log)); evaluated against **`front_board_wrapper` (`50` user I/Os, `880` LUTs, `846` FFs)** and **`rear_board_wrapper` (`112` user I/Os, `12,571` LUTs / `34,763` FFs unmodified; OR `2,764` LUTs / `1,989` FFs / `1` BRAM with optional BRAM)**:

| Candidate Part (`-1`) | Package & User I/Os | I/O Banks (`All HR: 1.2–3.3V`) | `PUDC_B` | LUT / FF / BRAM Tiles / MMCM | Rear Wrapper Unmodified (`FF`: `34,763`) | Rear Wrapper w/ Exp. BRAM (`FF`: `1,989`, `1` BRAM) | Feasibility Verdict (`HW-01..03 PENDING`) |
|---|---|---|---|---|---|---|---|
| **`XC7S50`** (`csga324` / `fgga484`) | `210` / `250` | `csga324`: `B14:50, B15:50, B16:10, B34:50, B35:50`<br>`fgga484`: `5 × 50` | `L15` (`csga324`)<br>`M19` (`fgga484`) | `32,600` / `65,200` / `75` / `5` | **FITS** (`38.6%` LUT, `53.3%` FF, `45–53%` I/O) | **FITS EASILY** (`8.5%` LUT, `3.1%` FF, `1.3%` BRAM) | Strong Spartan-7 option; `4–5` full `50`-pin `HR` banks cleanly separate Ejectors, Camera `VCCO`, & RS-485 |
| **`XC7A35T`** (`fgg484`) | `250` | `5 × 50` `HR` banks (`B14..16, B34..35`) | `U22` | `20,800` / `41,600` / `50` / `5` | **TIGHT** (`60.4%` LUT, `83.6%` FF) | **FITS EASILY** (`13.3%` LUT, `4.8%` FF, `2.0%` BRAM) | Viable cost-optimized `FGG484` baseline if BRAM delay is adopted; tight unmodified |
| **`XC7A50T`** (`fgg484`) | `250` | `5 × 50` `HR` banks | `U22` | `32,600` / `65,200` / `75` / `5` | **FITS** (`38.6%` LUT, `53.3%` FF, `WNS=+17.62 ns`) | **FITS EASILY** (`8.5%` LUT, `3.1%` FF, `WNS=+18.94 ns`) | Strong Artix-7 benchmark baseline; shares `FGG484` pinout across `35T/50T/100T` |
| **`XC7A100T`** (`fgg484`) | `285` | `B13:35` + `5 × 50` `HR` (`6` banks) | `U22` | `63,400` / `126,800` / `135` / `6` | **FITS** (`19.8%` LUT, `27.4%` FF, `39%` I/O) | **FITS EASILY** (`4.4%` LUT, `1.6%` FF, `0.7%` BRAM) | Maximum expansion headroom if `HW-05` adds multi-channel `RGB/NIR` processing |

*(Note: `XC7S25` remains excluded for unmodified FF RTL [`34,763 > 29,200` FFs] and tight on `150` I/Os even with BRAM.)*

---

## 3. Phase 3.8 Deliverables & New Integration Files Index

### Required Engineering Reports (Task 7)
1. [front_board_integration.md](../hardware/front_fpga/front_board_integration.md) — `front_board_wrapper` (`50` pins), SPI telemetry map, Vivado `OOC` & `xsim` results.
2. [rear_board_integration.md](../hardware/rear_fpga/rear_board_integration.md) — `rear_board_wrapper` (`112` pins), `hw_drv_en` safety lock, dual-bank `63`-ch partitioning & `PUDC_B`.
3. [fpga_wrapper_interface_specification.md](../hardware/fpga_wrapper_interface_specification.md) — Exact `216` / `372` / `557` bit reconciliation correcting Phase 3.4 errors + full SPI register map.
4. [fpga_memory_optimization_report.md](../hardware/fpga_memory_optimization_report.md) — Vivado-verified FF vs. `1 × RAMB36E1` study + `23,691`-cycle equivalence proof.
5. [phase3_8_integration_report.md](phase3_8_integration_report.md) — This master Phase 3.8 closure report.

### Provisional Wrappers, XDC Templates, Experimental Study & Verification Artifacts
* **Wrappers (`rtl/wrappers/`):** [spi_reg_slave.v](../rtl/wrappers/spi_reg_slave.v), [front_board_wrapper.v](../rtl/wrappers/front_board_wrapper.v), [rear_board_wrapper.v](../rtl/wrappers/rear_board_wrapper.v)
* **Provisional XDC Templates (`constraints/`):** [front_board_wrapper_provisional.xdc](../constraints/front_board_wrapper_provisional.xdc), [rear_board_wrapper_provisional.xdc](../constraints/rear_board_wrapper_provisional.xdc)
* **Experimental BRAM Study (`rtl/experimental/`):** [ejector_control_bram_exp.v](../rtl/experimental/ejector_control_bram_exp.v), [rear_node_top_bram_exp.v](../rtl/experimental/rear_node_top_bram_exp.v), [rear_board_wrapper_bram_exp.v](../rtl/experimental/rear_board_wrapper_bram_exp.v)
* **Testbenches & Logs:** [tb_ejector_bram_equiv.v](../sim_exp/tb_ejector_bram_equiv.v), [tb_wrapper_and_spi.v](../sim_exp/tb_wrapper_and_spi.v), [phase3_8_core_sims.log](../reports/phase3_8_core_sims.log), [phase3_8_xsim_exp.log](../reports/phase3_8_xsim_exp.log), [phase3_8_vivado_ooc.log](../reports/phase3_8_vivado_ooc.log)

---

## 4. Phase 3.8 Integration & Sign-Off Flow (Editable Mermaid)

```mermaid
flowchart TB
    CORE["14 Untouched Core RTL Files<br/>(Verified 10/10 in xsim v2025.1.0)"] --> WRAP["Phase 3.8 Board Wrappers<br/>Front: 50 Pins | Rear: 112 Pins"]
    WRAP --> XSIM_W["xsim: tb_wrapper_and_spi PASS<br/>(SPI + RS485 + 63ch + E-Stop)"]
    CORE --> BRAM_EXP["Experimental BRAM Delay Study<br/>(-94.3% FFs, -78% LUTs, 1 RAMB36E1)"]
    BRAM_EXP --> XSIM_EQ["xsim: tb_ejector_bram_equiv PASS<br/>(23,691 clks bit-exact match)"]
    WRAP & BRAM_EXP --> OOC["Vivado 2025.1 OOC Synthesis PASS<br/>(0 Errors, WNS +17.6 to +19.2 ns)"]
    OOC --> GATE{"User Confirmation<br/>HW-01..HW-12 & BRAM Opt?"}
    GATE -->|"Confirmed"| P39["Phase 3.9: Final Part Lock,<br/>Pinout .xdc & Place-and-Route"]
```

---

**STOP:** Phase 3.8 is complete. No core RTL has been modified and no final device or package pins have been assigned. Awaiting your approval of Phase 3.8 (including whether to adopt the `RAMB36E1` delay optimization and your confirmations for `HW-01` – `HW-12`) before proceeding.
