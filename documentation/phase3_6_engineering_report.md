# PHASE 3.6 Engineering Report: 63-Channel Ejector Driver Study

**Project:** Rice Sorting Machine FPGA System  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **PROVISIONAL ENGINEERING STUDY** — No RTL modified; no final MOSFET/driver ICs, package pins, BOM, or PCB files generated.

---

## 1. Phase 3.6 Deliverables Created

1. [driver_topology_comparison.md](../hardware/ejector_driver/driver_topology_comparison.md) — Trade-off comparison across Opto-Isolated MOSFET, Direct Low-Side MOSFET, and Smart Multi-Channel Low-Side Driver IC (`8` criteria, no final topology selected).
2. [63_channel_driver_detailed_analysis.md](../hardware/ejector_driver/63_channel_driver_detailed_analysis.md) — RTL-to-hardware mapping, `PUDC_B = VCCO_0` configuration rule, `63× 10 kΩ` pull-downs, `HW_DRV_EN`, `R_g`, banked power, and Safe-OFF truth table + Mermaid diagram.
3. [ejector_protection_design.md](../hardware/ejector_driver/ejector_protection_design.md) — Fast Zener/TVS vs. diode-only flyback analysis (`5 ms` close preservation), current sense, short-circuit, overtemperature, 4-bank fusing (`16+16+16+15`), and 3-layer hardware E-stop.
4. [ejector_thermal_analysis.md](../hardware/ejector_driver/ejector_thermal_analysis.md) — Pure symbolic equations ($I_{coil}$, $P_{cond}$, $P_{sw}$, $E_{fly}$, $T_J$, $C_{bulk}$, $I_{fuse}$) + clearly labeled illustrative placeholder example.
5. [phase3_6_ejector_sim.log](../reports/phase3_6_ejector_sim.log) — Live Vivado `xsim v2025.1.0` run log.

---

## 2. RTL Inspection & Vivado `xsim` Verification (`Exit Code 0`)

Inspected `ejector_control.v`, `rear_node_top.v`, and `data_buffer_63b.v` (preserved untouched) and ran `tb_data_buffer_63b`, `tb_ejector_control`, and `tb_rice_sorter_top` in Vivado `xsim v2025.1.0`:
* `tb_data_buffer_63b`: **ALL TESTS PASSED** (`426 ns`) — staging isolation, `OR`/`AND` merge, missing-Front Rear fallback.
* `tb_ejector_control`: **ALL TESTS PASSED** (`160800 ns`) — 4-line delay, simultaneous `Ch0/Ch31/Ch62` firing, `108`-line (`6.05 ms`) ON coalescing + `90`-line (`5.04 ms`) close guard, `force_all_off`, and autonomous `STOP`-drain closing `Ch2` without `decision_valid`.
* `tb_rice_sorter_top`: **ALL SYSTEM TESTS PASSED** (`350866.567 ns`) — end-to-end `4096`-px `56 µs` sync, simultaneous firing, CRC guard, link-break fallback, `STOP`, and recovery.

---

## 3. Missing Hardware Specifications Required Before Final Topology & Circuit Selection

| ID | Missing Parameter | Why It Blocks Final Ejector Design |
|---|---|---|
| `HW-10` | **Solenoid coil voltage (`V_SOL`), DC resistance (`R_coil`), steady/peak current (`I_coil`), inductance (`L_coil`)** | Required to size MOSFET `V_DS`/`I_D`/`R_DS(on)` or check smart-driver IC thermal limits, Zener flyback clamping voltage, bank fuses, bulk capacitors, and copper trace widths. |
| `HW-11` | **Ejector isolation preference (`Opto-Isolated` vs. `Non-Isolated`)** | Determines whether `63` optocouplers/digital isolators + isolated `V_DRV` supply are required between `DGND` and `PGND_SOL`. |
| `HW-03` | **Rear FPGA `VCCO` (`3.3V` vs. `2.5V` vs. `1.8V`)** | Determines whether FPGA pins can drive `3.3V` buffers/smart-drivers directly or require voltage level translation. |
| `HW-01` | **Exact Xilinx FPGA part & package** | Required to verify `≥ 63` contiguous HR I/O pins and `PUDC_B` bank pinout before XDC assignment. |
| `HW-12` | **Bulk PSU rating & expected max simultaneous channels ($N_{sim}$ / duty cycle $D$)** | Required to size main `V_SOL` power supply, E-stop contactor, and thermal cooling. |

---

## 4. Recommended Next Step

Wait for user review of Phase 3.6 and confirmation of **`HW-01`, `HW-03`, `HW-10`, `HW-11`, `HW-12`** (or approval to proceed to **Phase 3.7 – Provisional FPGA Pin Allocation Plan**).
