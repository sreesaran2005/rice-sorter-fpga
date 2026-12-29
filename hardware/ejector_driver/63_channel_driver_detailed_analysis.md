# PHASE 3.6: Detailed 63-Channel Ejector Driver Engineering Analysis (Provisional)

**RTL Sources Inspected:** [`ejector_control.v`](../../rtl/rear/ejector_control.v), [`rear_node_top.v`](../../rtl/rear/rear_node_top.v), [`data_buffer_63b.v`](../../rtl/rear/data_buffer_63b.v)  
**Status:** **PROVISIONAL** — `HW-01`, `HW-03`, `HW-10`, `HW-11`, `HW-12` remain **`PENDING`**. No part numbers or package pins are assigned.

---

## 1. RTL-to-Hardware Interface Verification (`ejector_control` & `rear_node_top`)

| Behavior | Verified RTL Implementation | Hardware Implication |
|---|---|---|
| **63 Simultaneous Channels** | `ejector_out[62:0]` (`reg`, active-HIGH) updated on a single `clk_40m` rising edge when `step_fsm = delayed_valid || drain_tick`. | All `63` channels experience **zero FPGA-internal channel skew**; external driver propagation skew (`< 1–5 µs`) is negligible compared to `6 ms` valve inertia. |
| **Programmable Flight Delay** | `delay_mem[0:511]` (`512 × 63` BRAM); `flight_delay_lines[8:0]` (`0..511` $\rightarrow$ `0..28.616 ms`). | Compensates physical fall height between Rear/Front optical scan plane and the `270 mm` nozzle bar (`~4.2 mm` spacing). |
| **Pulse Timing (`7 ms` ON / `5.04 ms` OFF)** | `DEF_ON_LINES = 125` (`7.00 ms`, tunable via `pulse_on_lines`); `DEF_OFF_LINES = 90` (`5.04 ms`, tunable via `close_guard_lines`). | External flyback clamping must allow coil current decay inside `< 1–2 ms` so the valve meets its `5 ms` mechanical close spec. |
| **`STOP`-Drain & Reset** | Async `negedge rst_n` clears `ejector_out <= 63'd0`. When `sync_running` drops (`STOP`), `drain_tick` autonomously ticks every `56 µs` (`2240` clks) until active valves reach `V_IDLE` (`0`). | Prevents valves freezing ON when optical line ticks halt. |
| **Emergency & Sync-Loss Force-Off** | `rear_node_top.v`: `.force_all_off(force_ejector_off || sync_lost_err)` clears all `63` bits in **1 clock (`25 ns`)**. | Hardware E-Stop wires to **both** `force_ejector_off` AND an independent bulk-power contactor cutting `V_SOLENOID`. |

---

## 2. Provisional 63-Channel Stage Design & FPGA Safety Interface

### 2.1 FPGA Output Polarity, `PUDC_B`, & External Pull-Down Guarantee
* **Active-HIGH Logic (`1 = Fire`, `0 = Off`):** Chosen intentionally so unpowered, reset, tri-stated, or broken-wire conditions naturally default to `0 V` (`OFF`).
* **Configuration-Time Safety (`PUDC_B` Pin on Xilinx 7-Series):**
  * During FPGA power-up and bitstream loading (`PROGRAM_B`/`INIT_B` until `DONE = 1`), Xilinx SelectIO pins are tri-stated—**UNLESS `PUDC_B` (`Pull-Up During Configuration`) is tied LOW**, which enables internal `~10–50 kΩ` weak pull-ups on **every** user I/O pin!
  * **MANDATORY RULE:** Tie **`PUDC_B` HIGH to `VCCO_0`** (via `≤ 1 kΩ` resistor) on the Rear FPGA schematic so internal pull-ups stay **disabled** during configuration, preventing all `63` pneumatic valves from blasting open simultaneously at power-on!
* **Dual External Pull-Downs:**
  * Place **`10 kΩ` pull-down resistors to `DGND`** on all `63` FPGA `ejector_out[62:0]` traces right near the FPGA/buffer inputs.
  * Place a second **`10 kΩ–47 kΩ` gate-to-source pull-down** at each discrete MOSFET (if discrete MOSFETs are used) so disconnected driver cables remain `OFF`.
* **Hardware Output-Enable Gating (`HW_DRV_EN`):**
  * Optional non-inverting `3-state` or `AND`-gate buffer banks (`8 ×` octal buffers) gated by **`FPGA_DONE & !ESTOP_ACTIVE & PWR_GOOD`** add a **100% hardware guarantee** that zero valves can fire until FPGA configuration succeeds (`DONE = 1`) and E-Stop is clear!

### 2.2 Gate Resistors, Flyback, Current Sense & Bank Protection
* **Gate Resistors (`R_g`):** `22 Ω – 100 Ω` per channel limits peak FPGA/buffer sourcing current (`I_peak = V_drv / R_g`, keeping simultaneous `63`-channel I/O bank `VCCIO` surge within FPGA bank `I_CCO` limits!) and suppresses gate-lead ringing.
* **Flyback Clamp:** Active Zener/TVS or Schottky+Zener drain clamp (avoid slow diode-only clamp across coil, which extends release time past `5 ms`).
* **Banked Power & Fusing (`4` Banks):** Partition `63` channels into `4` banks (`16 + 16 + 16 + 15`), each with its own fuse/eFuse, local bulk + ceramic decoupling, and optional current-sense shunt (`0.01–0.05 Ω` high-side or per-channel smart-driver sense) for coil open/short diagnostics.

---

## 3. End-to-End Safe-OFF Guarantee Matrix

| Machine Condition | FPGA State | Hardware Safety Layer | Guaranteed Valve State |
|---|---|---|---|
| **Power-Up / Rails Ramping** | POR holds `rst_n = 0`; `DONE = 0`; `PUDC_B = 1` (tri-state) | `63× 10 kΩ` pull-downs + `HW_DRV_EN` gate (`DONE=0`) + E-Stop relay open | **ALL 63 OFF** |
| **FPGA Bitstream Loading** | I/O tri-stated (`PUDC_B = 1`) | `63× 10 kΩ` pull-downs + `HW_DRV_EN = 0` | **ALL 63 OFF** |
| **Reset Asserted (`rst_n = 0`)** | `ejector_out <= 63'd0` asynchronously | Pull-downs hold gates at `0 V` | **ALL 63 OFF** |
| **Operator `STOP` (`run_enable = 0`)** | `eject_enable = 0`; `drain_tick` closes active valves cleanly | Software-free autonomous `56 µs` drain | **Drains to ALL 63 OFF** |
| **Sync Cable Break / `sync_lost_err`** | `force_all_off = 1` clears `ejector_out` in `25 ns` | Pull-downs keep gates `0 V` | **ALL 63 OFF (`25 ns`)** |
| **Emergency Stop (`E-Stop`)** | `force_ejector_off = 1` clears `ejector_out` in `25 ns` | Independent E-Stop relay cuts `V_SOLENOID` + kills `HW_DRV_EN` | **ALL 63 OFF (Dual-Redundant)** |

---

## 4. Editable Safety & Driver Architecture Diagram (Mermaid)

```mermaid
flowchart TB
    subgraph REAR_FPGA["Rear FPGA (rear_node_top)"]
        EC["ejector_control (63ch)<br/>ejector_out[62:0]"]
        DONE_PIN["FPGA DONE + PWR_GOOD"]
        ESTOP_PIN["force_ejector_off"] --> EC
        SYNC_WD["sync_lost_err (64us WD)"] --> EC
    end

    subgraph HW_INTERLOCK["Hardware Startup & E-Stop Interlock (Independent of RTL)"]
        PUDC["PUDC_B = VCCO_0 (Disable Config Pull-Ups)"]
        PD["63x 10k Pull-Downs to DGND"]
        ESTOP_SW["Physical E-Stop Switch"] -->|"Hardware Gate Kill"| GATE_EN["HW_DRV_EN = DONE & !ESTOP & PG"]
        ESTOP_SW -->|"Hard Power Cut"| CONTACTOR["Safety Relay / Contactor"]
        DONE_PIN --> GATE_EN
    end

    subgraph DRV_ARRAY["63-Ch Driver Array (4 Banks: 16+16+16+15, Topology PENDING HW-10/11)"]
        AND_BUF["Buffer / Opto / Smart Driver Enable"]
        SWITCH["63x Low-Side Switches + Fast Flyback Clamps"]
        FUSE["4x Bank Fuses + Bulk Decoupling + Current Sense"]
    end

    V_SOL_IN["V_SOLENOID Input (PENDING HW-10, HW-12)"] --> CONTACTOR --> FUSE --> COILS["63 Solenoid Coils"]
    COILS --> SWITCH
    EC -- "ejector_out[62:0]" --> PD --> AND_BUF --> SWITCH
    GATE_EN --> AND_BUF
```
