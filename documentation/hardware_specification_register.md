# Hardware Specification Register (Phase 3.2)

**Project:** FPGA-Based Front and Rear Line Scan Camera Synchronization for a Rice Sorting Machine  
**Tools:** Google Antigravity AI + Xilinx Vivado (`2025.1`) ONLY  
**Status:** **PENDING USER CONFIRMATION** — Do not finalize package pin `.xdc`, PCB schematics, BOM, or bitstreams until every `PENDING` item below is confirmed.

---

## 1. Summary Register

| ID | Specification Item | Status | Provisional Design Possible? | Blocking Phases |
|---|---|---|---|---|
| `HW-01` | Exact Xilinx FPGA part, package, and speed grade | **PENDING** | Yes (RTL-only; cannot generate final bitstream/pinout) | 3.7 – 3.12 |
| `HW-02` | FPGA development board vs. custom carrier PCB | **PENDING** | Yes (block-level architecture only) | 3.3, 3.4, 3.7, 3.12 |
| `HW-03` | FPGA I/O bank voltage (`VCCO`) | **PENDING** | Yes (assume `3.3V` LVCMOS bank vs. level shifters) | 3.3 – 3.8, 3.12 |
| `HW-04` | Camera model and physical data interface | **PENDING** | Partial (RTL accepts `4-tap` or pre-binned `63b` bus) | 3.3, 3.4, 3.12 |
| `HW-05` | Camera pixel bit depth & color channels | **PENDING** | Yes (`8-bit` mono threshold in `pixel_binner_63ch.v`) | 3.3, 3.4, 3.12 |
| `HW-06` | Camera tap configuration (`1 / 2 / 4 / 8` taps) | **PENDING** | Partial (`4-tap @ 40 MHz` provisional; `1-tap @ 40 MHz` fails `56 µs`) | 3.3, 3.4, 3.9 |
| `HW-07` | Camera pixel clock & trigger (`EXSYNC/LVAL`) levels | **PENDING** | Yes (external transceiver/level-translator placeholder) | 3.3, 3.4, 3.12 |
| `HW-08` | RS-485 transceiver & galvanic isolation requirement | **PENDING** | Yes (non-isolated vs. isolated RS-485 options) | 3.5, 3.12 |
| `HW-09` | Five-metre cable grounding & shielding topology | **PENDING** | Yes (shielded Cat5e/Cat6 single-point ground scheme) | 3.5, 3.12 |
| `HW-10` | Solenoid coil voltage & peak/hold current | **PENDING** | Yes (`12/24 VDC` low-side MOSFET template) | 3.6, 3.12 |
| `HW-11` | Ejector driver topology & isolation | **PENDING** | Yes (logic-level MOSFET vs. opto-isolated driver stage) | 3.4, 3.6, 3.12 |
| `HW-12` | System power supply rails & surge ratings | **PENDING** | Yes (block power tree only; no regulator sizing) | 3.3, 3.4, 3.6, 3.12 |

---

## 2. Detailed Specification Audit

### `HW-01`: Exact Xilinx FPGA Part, Package, and Speed Grade
* **Why It Is Required:** Vivado synthesis, BRAM/LUT utilization, clock/MMCM primitive selection (`MMCME2` vs. `PLLE2`), pin-count verification (Rear FPGA needs `≥ 63` ejector outputs + camera inputs + RS-485 + config/debug pins), and timing closure (`WNS >= 0 ns` @ `40 MHz`) require the exact device, package, and speed grade.
* **Current Status:** `PENDING` (note: `scripts/create_front_project.tcl` and `scripts/create_rear_project.tcl` enforce `-tclargs <PART>` and refuse to run with a guessed part).
* **Information Required From User:** Exact Xilinx part number for Front and Rear boards (e.g., Artix-7 `XC7A35T-1FTG256C`, Spartan-7 `XC7S50-1FGGA484I`, or Zynq-7000 `XC7Z020-1CLG400I`), and whether Front and Rear use identical or different FPGAs.
* **Provisional Design Possible?** **Yes (RTL & architectural planning only).** Synthesis, implementation, and pin assignment cannot be finalized without this.

### `HW-02`: FPGA Development Board vs. Custom Carrier PCB
* **Why It Is Required:** Determines whether clock oscillators, flash configuration memory, JTAG header, voltage regulators, and level-translators already exist on a COTS SoM/dev board (e.g., Digilent Arty/Cmod/ZedBoard or Trenz SoM) or must be designed from scratch on custom Front/Rear PCBs. Also dictates available user I/O headers (Pmod/FMC/GPIO count for `63` ejector channels).
* **Current Status:** `PENDING`
* **Information Required From User:** Exact commercial dev board / SoM model name (if used), or confirmation that custom Front and Rear FPGA carrier PCBs are being designed.
* **Provisional Design Possible?** **Yes.** Provisional Front/Rear hardware block diagrams can separate FPGA core circuits from carrier peripherals.

### `HW-03`: FPGA I/O Bank Voltage (`VCCO`)
* **Why It Is Required:** Determines legal Vivado `IOSTANDARD` (`LVCMOS33`, `LVCMOS25`, `LVCMOS18`, `LVDS_25`, `LVDS`), input clamping limits, and whether voltage level translators are required between the FPGA and `3.3V`/`5V` RS-485 transceivers, camera lines, and MOSFET gate drivers. (E.g., Xilinx 7-series HP banks support max `1.8V`, while HR banks support `3.3V` and `2.5V`).
* **Current Status:** `PENDING`
* **Information Required From User:** `VCCO` voltage of each I/O bank assigned to: (a) clock/reset, (b) camera interface, (c) RS-485 link, and (d) 63 ejector drivers.
* **Provisional Design Possible?** **Yes.** RTL is voltage-agnostic; provisional hardware diagrams can assume `3.3V` HR banks with level-translator notes if `1.8V` banks are used.

### `HW-04`: Camera Model and Physical Data Interface
* **Why It Is Required:** Dictates the Front/Rear camera front-end hardware (Camera Link MDR26 `Channel Link` deserializer chips, `LVDS_25` `ISERDESE2` inputs, Sub-LVDS `1.8V` receiver termination, Parallel CMOS header, or GigE/CoaXPress PHY) and the FPGA pin count.
* **Current Status:** `PENDING`
* **Information Required From User:** Exact line-scan camera make/model (or CMOS sensor part number) and electrical interface standard.
* **Provisional Design Possible?** **Partial.** Current RTL exposes both a `4-tap × 8-bit` parallel bus (`USE_PIXEL_BINNER=1`) and a direct `63-bit` defect input (`USE_PIXEL_BINNER=0`), leaving sensor PHY deserialization modular.

### `HW-05`: Camera Pixel Bit Depth & Color Channels
* **Why It Is Required:** `pixel_binner_63ch.v` currently accepts `8-bit` monochrome intensity (`PIX_BITS = 8`) with a single `< defect_thresh` comparison. If the camera outputs `10-bit`/`12-bit` pixels or `RGB` (`24-bit`/`36-bit` per pixel for color sorting of discolored/chalky/spotted rice), wire widths, Camera Link tap packing, and defect thresholding logic must match.
* **Current Status:** `PENDING`
* **Information Required From User:** Pixel format (Monochrome vs. RGB/NIR) and bit depth (`8`, `10`, or `12` bits per pixel/channel).
* **Provisional Design Possible?** **Yes.** `PIX_BITS` is parameterized in `pixel_binner_63ch.v`.

### `HW-06`: Camera Tap Configuration (`1 / 2 / 4 / 8` Taps)
* **Why It Is Required:** **Timing-critical.** At `40 MHz` (`25 ns`), a `56 µs` interval has only `2,240` clock cycles:
  * `1-tap @ 40 MHz` (`4,096` cycles = `102.4 µs`) **violates `56 µs`**.
  * `2-tap @ 40 MHz` (`2,048` cycles = `51.2 µs`) leaves only `4.8 µs` (`192` cycles), which is shorter than `10 Mbps` Manchester transmission (`12.2 µs`) unless upgraded to `20–40 Mbps` or 1-line pipelined.
  * `4-tap @ 40 MHz` (`1,024` cycles = `25.6 µs`) leaves `30.4 µs`, fitting `10 Mbps` TX+ACK (`16.65 µs`) cleanly with `24.6%` margin.
* **Current Status:** `PENDING`
* **Information Required From User:** Number of parallel pixel taps/lanes output per clock (or whether the camera outputs `≥ 80–160 MHz` serial/LVDS requiring an internal Vivado MMCM).
* **Provisional Design Possible?** **Partial.** Provisional architecture assumes `4-tap @ 40 MHz` (`25.6 µs`).

### `HW-07`: Camera Pixel Clock & Trigger (`EXSYNC` / `LVAL`) Voltage Levels
* **Why It Is Required:** Determines whether `cam_line_trig` can drive the camera trigger directly (`3.3V` TTL/LVCMOS) or needs a differential RS-422/LVDS driver, optocoupler (`5V`/`24V` industrial PLC trigger), or Camera Link `CC1` driver. Also confirms whether pixel clock is synchronous with FPGA `40 MHz` or requires an async CDC FIFO.
* **Current Status:** `PENDING`
* **Information Required From User:** Trigger input type (`3.3V` CMOS, `5V` TTL, `RS-422`, `24V` opto, or `CC1` over Camera Link) and pixel clock frequency/standard.
* **Provisional Design Possible?** **Yes.** Provisional circuit can show an external configurable trigger buffer/driver block.

### `HW-08`: RS-485 Transceiver & Galvanic Isolation Requirement
* **Why It Is Required:** Over a `5 m` cable inside a rice sorter (high-current pneumatic solenoids, feeders, AC motors), ground potential differences (`GPD`) can exceed standard `±7 V..+12 V` RS-485 common-mode limits if Front and Rear cabinets sit on separate power supplies. Galvanic isolation (isolated RS-485 transceivers + isolated DC-DC) eliminates ground loops; non-isolated `3.3V` RS-485 transceivers (`10–50 Mbps` rated) cost less if a common low-impedance star ground exists.
* **Current Status:** `PENDING`
* **Information Required From User:** Confirm whether Front and Rear boards require **galvanic isolation** across the `5 m` RS-485 link or share a unified low-noise DC ground, and target baud margin (`10 Mbps` vs. `20+ Mbps` headroom).
* **Provisional Design Possible?** **Yes.** Both isolated and non-isolated dual-pair RS-485 circuit options can be evaluated in Phase 3.5.

### `HW-09`: Five-Metre Cable Grounding & Shielding Topology
* **Why It Is Required:** Controls EMI pickup, reflections, and ground loops on the `5 m` link. Determines connector pinout (`RJ45` vs. industrial `M12` / `DB9` / `terminal block`), cable impedance (`100 Ω` Cat5e/6 vs. `120 Ω` RS-485 cable), termination resistor values (`100 Ω` / `120 Ω` + fail-safe biasing), and shield termination (`direct chassis bond` vs. `RC AC-shield ground` at Rear).
* **Current Status:** `PENDING`
* **Information Required From User:** Preferred cable/connector type, whether power travels inside the same cable, and chassis earthing setup between Front and Rear frames.
* **Provisional Design Possible?** **Yes.** Standard TIA/EIA-485 termination + fail-safe biasing + single-point chassis shield scheme can be prepared provisionally.

### `HW-10`: Solenoid Coil Voltage & Peak/Hold Current
* **Why It Is Required:** Essential to size MOSFET `V_DS(max)`, `R_DS(on)`, continuous/pulse `I_D`, flyback/TVS clamping energy ($E = \frac{1}{2} L I^2$), PCB copper trace widths, fuses, and bulk decoupling capacitors. For example, if all `63` ejectors fire simultaneously at `1 A` each, peak manifold current is **`63 A`**! (Even 20 simultaneous ejectors = `20 A` inductive switching transient).
* **Current Status:** `PENDING`
* **Information Required From User:** Pneumatic valve manufacturer/model (or coil voltage `12 VDC` / `24 VDC`, steady coil current / resistance / wattage, and whether peak-and-hold PWM is required or already integrated inside the valve manifold).
* **Provisional Design Possible?** **Yes (topology only).** Exact MOSFET part number, fuse rating, and trace/bulk-cap sizing cannot be finalized without coil current & voltage.

### `HW-11`: Ejector Driver Topology & Isolation
* **Why It Is Required:** Determines Rear FPGA board complexity and EMI immunity. Options include: (a) direct `3.3V` logic-level low-side N-MOSFETs, (b) `3.3V -> 5V/12V` gate driver buffers (`74HC` / MOSFET gate drivers) + N-MOSFETs, (c) integrated multi-channel smart low-side drivers with built-in thermal/overcurrent/flyback clamps, or (d) optocoupler-isolated driver bank separating `24 VDC` pneumatic ground from Rear FPGA digital ground. Also determines whether `63` individual FPGA pins or serialized shift-register expansion is preferred (current RTL drives `63` direct parallel pins `ejector_out[62:0]` for zero serial skew).
* **Current Status:** `PENDING`
* **Information Required From User:** Preference on optical isolation between Rear FPGA and solenoid `24V/12V` ground, and whether the `63` valves connect directly to the Rear FPGA board or via a separate driver daughterboard/ribbon.
* **Provisional Design Possible?** **Yes.** Phase 3.6 can compare isolated vs. non-isolated topologies against the `63`-pin direct RTL interface.

### `HW-12`: System Power Supply Ratings
* **Why It Is Required:** Front FPGA (`VCCINT`, `VCCBRAM`, `VCCAUX`, `VCCO`), Rear FPGA, Camera modules, RS-485 transceivers (plus isolated DC-DC if isolated), and the `63`-channel pneumatic manifold each require clean, sequenced, surge-tolerant power rails with brownout reset supervision.
* **Current Status:** `PENDING`
* **Information Required From User:** Primary machine input supply voltage (e.g., `24 VDC` industrial rail, `12 VDC`, or `110/230 VAC` PSU), camera supply voltage/wattage, and bulk valve supply capacity.
* **Provisional Design Possible?** **Yes (power tree architecture only).** Regulator IC current ratings and bulk capacitance cannot be finalized without `HW-01`, `HW-04`, and `HW-10`.

---

## 3. Recommended Minimum Confirmation Set to Unblock Phases 3.3–3.12

To proceed cleanly without inventing hardware parameters, please confirm at least:
1. **FPGA Board / Part (`HW-01`, `HW-02`, `HW-03`):** Exact Xilinx FPGA part/board & `VCCO`.
2. **Camera Interface (`HW-04`–`HW-07`):** Interface type, pixel taps (`2/4/8`), bit depth, and trigger voltage.
3. **RS-485 Link (`HW-08`, `HW-09`):** Isolated vs. non-isolated `5 m` link.
4. **Ejectors & Power (`HW-10`–`HW-12`):** Solenoid coil voltage (`12/24 VDC`), current per valve, isolation preference, and main input DC rail.
