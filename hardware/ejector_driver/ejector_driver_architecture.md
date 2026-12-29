# PHASE 3.4: 63-Channel Pneumatic Ejector Driver Architecture (Provisional)

**Controlled RTL Module:** [`ejector_control.v`](../../rtl/rear/ejector_control.v) via [`rear_node_top.v`](../../rtl/rear/rear_node_top.v)  
**Status:** **PROVISIONAL** — Solenoid coil voltage (`HW-10`), peak/hold current (`HW-10`), and galvanic/optical isolation preference (`HW-11`) remain **`PENDING`**. No final MOSFET/driver IC part numbers or PCB copper dimensions are assigned.

---

## 1. Timing & Control Behavior Verified Directly from RTL

Inspected directly in `ejector_control.v` and `rear_node_top.v`:
* **Channel Count:** `NUM_EJECTORS = 63` (`ejector_out[62:0]`, active-HIGH to fire).
* **Simultaneous Output Latch:** All `63` bits of `ejector_out[62:0]` update on the **exact same `40 MHz` rising clock edge** (`step_fsm = delayed_valid || drain_tick`), eliminating serial communication latency skew across the `270 mm` chute (`~4.2 mm` pitch).
* **Flight-Delay Memory:** `512 × 63` circular BRAM (`DELAY_DEPTH = 512`, `DELAY_ADDR_W = 9`), supporting `0` to `511` lines (`0` to `28.616 ms` @ `56 µs/line`) of optical-to-nozzle alignment.
* **Valve ON Pulse (`6 ms` Open Requirement):** `DEF_ON_LINES = 125` (`125 × 56 µs = 7.00 ms`), tunable at runtime via `pulse_on_lines[9:0]` (must be `≥ 108` lines = `6.048 ms` to cover the `6 ms` mechanical opening time). Multi-line detections of the same grain are coalesced in `V_OPEN` without re-triggering.
* **Valve OFF Guard (`5 ms` Close Requirement):** `DEF_OFF_LINES = 90` (`90 × 56 µs = 5.04 ms`), tunable via `close_guard_lines[9:0]`, enforcing full valve closing before re-actuation in `V_CLOSE_GUARD`.
* **Autonomous `STOP`-Drain Safety:** If `decision_valid` stops (`run_enable = 0`), `drain_tick` fires after `LINE_PERIOD_CLKS + 16` (`2256` clks) and every `2240` clks thereafter so open valves finish closing to `0` (`V_IDLE`) instead of staying locked ON.
* **Emergency & Fault Shutoff:** `rear_node_top.v` drives `.force_all_off(force_ejector_off || sync_lost_err)`, forcing all `63` `ejector_out` channels to `0` in **1 clock cycle** (`25 ns`) on hardware E-stop or `64 µs` lost-sync fault.

---

## 2. Provisional 63-Channel Output Driver Stage Architecture

### Topology Alternatives (Pending `HW-10` & `HW-11`)

| Topology | Signal Path (`FPGA -> Valve`) | Advantages | Disadvantages |
|---|---|---|---|
| **Option A: Opto-Isolated Low-Side Driver** | `FPGA Pin` $\rightarrow$ `Buffer` $\rightarrow$ `High-Speed Optocoupler` $\rightarrow$ `Gate Driver + N-MOSFET` $\rightarrow$ `Solenoid` | **Complete ground isolation** between `24V/12V` inductive coil return currents and sensitive `3.3V` FPGA/camera logic | Higher BOM cost & board area (`63` optocoupler channels, e.g., `16×` quad optos) |
| **Option B: Non-Isolated Logic/Buffered Low-Side MOSFET** | `FPGA Pin` $\rightarrow$ `Series R_g` + `10k Pull-Down` $\rightarrow$ `ESD/Buffer` $\rightarrow$ `Logic-Level N-MOSFET` $\rightarrow$ `Solenoid` | Lowest cost, smallest PCB footprint, direct `3.3V` drive (or `5V/12V` gate driver IC) | Shares `GND` return with FPGA unless carefully star-grounded; higher inductive ground-bounce risk |
| **Option C: Integrated Smart Low-Side Driver ICs** | `FPGA Pin` $\rightarrow$ `Multi-Channel Protected Low-Side Driver` $\rightarrow$ `Solenoid` | Built-in **overcurrent limit, overtemperature shutdown, and active drain clamp** per channel | Pinout/channel count (e.g., `8×` 8-ch ICs); check current rating vs. `HW-10` |

### Per-Channel Passive & Protection Elements (Required Regardless of Topology)
1. **Safe Default OFF State (Power-Up / FPGA Configuration / `rst_n`):**
   * During FPGA configuration (`PROGRAM_B`/`INIT_B`, before `DONE=1`), Xilinx I/O pins are tri-stated (make sure external `PUDC_B` is tied HIGH so internal pull-ups do **NOT** activate during config!).
   * Every one of the `63` lines **must** include an external **`10 kΩ` pull-down resistor to `GND`** right at the FPGA/buffer output (plus a second **`10 kΩ`–`100 kΩ` gate-to-source pull-down** at each MOSFET) guaranteeing `V_GS = 0 V` (`VALVE OFF`) at power-up, reset, and fault.
2. **Gate Series Resistor (`R_g`, e.g., `22–100 Ω`):** Limits FPGA/driver peak charge current during `63`-channel simultaneous turn-on and damps gate ringing.
3. **Flyback & Inductive Clamp Protection:**
   * Solenoid coils store $E = \frac{1}{2} L I^2$ and generate negative/positive inductive spikes on turn-off (`V_L = -L \cdot dI/dt`).
   * **Note on Valve Closing Time (`5 ms`):** A simple slow rectifier diode directly across the coil slows current decay and can *extend* valve close time beyond `5 ms`! Use either a **Schottky diode + Zener clamp (`V_Z`, e.g., `24V–36V` back-to-back)** or **avalanche-rated MOSFET / smart driver active clamp** sized after `HW-10` (`L`, `I_coil`) is confirmed so magnetic energy dissipates fast enough to preserve the `5 ms` close time!
4. **Solenoid Power Distribution, Current & Thermal Protection:**
   * Group the `63` ejectors into modular banks (e.g., `4` banks of `16` channels: `16+16+16+15`) with dedicated **PTC resettable fuses / eFuses**, local **low-ESR bulk electrolytic + ceramic bypass capacitors** (`HW-12`: `PENDING`) right at the manifold supply bus to absorb simultaneous-firing `dI/dt` surges, and Kelvin-returned heavy power planes (`PGND`).
   * Thermal relief: copper pour heatsinking + thermal vias under MOSFET/driver pads, plus temperature sensor / smart-driver `FAULT#` wired into `force_ejector_off`.
5. **Hardware Emergency Shutdown (`E-Stop`):**
   * Dual-layer safety: (1) External E-Stop / interlock drives `force_ejector_off = 1` (FPGA clears all `63` bits in `25 ns`), **AND** (2) hardware safety relay / high-side bulk contactor physically disconnects `V_SOLENOID` from the manifold independent of FPGA firmware.

---

## 3. Editable Block Diagram Source (Mermaid)

```mermaid
flowchart LR
    subgraph FPGA_OUT["Rear FPGA (ejector_control)"]
        FSM63["63 Parallel Valve FSMs<br/>(6ms+ ON / 5ms+ OFF / STOP-Drain)"]
        ESTOP_IN["force_ejector_off<br/>(|| sync_lost_err)"] --> FSM63
    end

    subgraph SAFE_STAGE["Safe Default OFF & Isolation (PENDING HW-11)"]
        PD1["63x 10k Pull-Downs<br/>(PUDC_B=1 during config)"]
        BUF["Buffers / Optocouplers<br/>(Optional Isolation Barrier)"]
        RG["Gate Resistors +<br/>Gate-Source Pull-Downs"]
    end

    subgraph PWR_STAGE["Power Switching & Clamping (PENDING HW-10, HW-12)"]
        FET["63x Low-Side N-MOSFETs /<br/>Smart Protected Drivers"]
        FLY["Fast Flyback Clamps<br/>(Zener+Diode / Active Clamp)"]
        BULK["Banked Fuses + Bulk Caps +<br/>Hardware E-Stop Contactor"]
    end

    FSM63 -- "ejector_out[62:0]" --> PD1 --> BUF --> RG --> FET
    BULK -- "V_SOLENOID (4 Banks)" --> SOL["63 Pneumatic Solenoid Coils<br/>(270 mm Chute)"]
    SOL <--> FLY
    SOL --> FET --> PGND["Solenoid PGND (Star / Isolated)"]
```
