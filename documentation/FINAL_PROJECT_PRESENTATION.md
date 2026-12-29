# Final Academic Project Presentation (10-Slide Deck)

> **Usage Note:** Designed in clean Markdown slide format (`---` slide dividers) for B.E. Electronics and Communication Engineering (ECE) project evaluation. All technical numbers are verified directly from [FINAL_PROJECT_REPORT.md](FINAL_PROJECT_REPORT.md), [FINAL_SYSTEM_ARCHITECTURE.md](FINAL_SYSTEM_ARCHITECTURE.md), and [FINAL_VERIFICATION_REPORT.md](FINAL_VERIFICATION_REPORT.md). Fill the institutional placeholders on **Slide 1** before presenting or exporting to PDF/PPTX.

---

<!-- SLIDE 1 -->
# Slide 1: Title and Team Details

## **Rice Sorting Machine Using Dual-FPGA Architecture**
### *Front and Rear Line Scan Camera Synchronization and 63-Channel Ejector Control*

<br/>

| Project Presentation Field | Submission Entry *(Student to Fill Placeholders)* |
|---|---|
| **Program / Branch** | `<B.E. Electronics and Communication Engineering — PLACEHOLDER>` |
| **Student Team** | `<STUDENT_1 NAME (USN / ROLL NO.) — PLACEHOLDER>`<br/>`<STUDENT_2 NAME (USN / ROLL NO.) — PLACEHOLDER>` |
| **Project Guide** | `<GUIDE NAME & DESIGNATION — PLACEHOLDER>` |
| **Department & Institution** | `<DEPARTMENT OF ECE, COLLEGE / UNIVERSITY NAME — PLACEHOLDER>` |
| **Academic Year / Date** | `<2025–2026 — PLACEHOLDER>` / `2026-12-04` |
| **EDA & Verification Tools** | Xilinx Vivado `2025.1`, Vivado Simulator (`xsim v2025.1.0`), Google Antigravity AI |
| **Project Status** | **RTL Simulation (`14/14` PASS) & Vivado OOC Synthesis Complete — Physical Hardware & Lab Testing `PENDING`** |

> **Speaker Notes:** Welcome to our final-year B.E. ECE project presentation on a Dual-FPGA synchronization and 63-channel ejector controller for an industrial rice sorting machine. This presentation covers the system architecture, RTL optimizations, Vivado `2025.1` simulation and out-of-context synthesis results, and clearly separates verified digital design from pending physical hardware implementation.

---

<!-- SLIDE 2 -->
# Slide 2: Abstract and Introduction

### Introduction — Why Dual-Camera Optical Rice Sorting?
* Optical color sorters inspect falling rice streams in real time to eject discolored, chalky, or foreign grains using compressed-air nozzles.
* A single camera misses surface defects on the back side of a tumbling rice kernel; **opposing Front and Rear line scan cameras** eliminate blind spots across the chute.
* General-purpose microcontrollers cannot reliably guarantee microsecond synchronization across `4,096` pixels and `63` high-speed valves simultaneously — **FPGAs** provide deterministic parallel hardware timing.

### Project Abstract Summary
* **Architecture:** Deterministic **Dual-Xilinx FPGA** Master/Slave architecture clocked at **`40.000 MHz`** (`25.000 ns` cycle).
* **Scan Rate & Resolution:** Synchronizes opposing **`4,096`-pixel** cameras every **`56.000 µs`** (`17.857 kHz`, `2,240` clock cycles per line) across **`63` ejector channels** (`~4.2 mm` spacing).
* **Interconnect:** Uses a **`5 m`** dual-pair RS-485 link (`SYNC_DIFF` timing + **`10.000 Mbps` Manchester `DATA_DIFF`** with `CRC-16-CCITT`).
* **Verified Results:** **`14 / 14` Vivado `xsim` testbenches PASSED (`0` failures)**; hardened Block RAM (`1 × RAMB36E1`) reduced Rear FPGA flip-flops by **`94.50%`** (`34,589` $\rightarrow$ `1,902` FFs); Vivado Out-of-Context synthesis achieved **`0` errors** (`WNS >= +18.879 ns`).

> **Key Term — FPGA (Field Programmable Gate Array):** Reconfigurable digital logic hardware where camera capture, serial decoding, and all 63 valve timers execute concurrently in hardware rather than sequential software loops.
>
> **Speaker Notes:** Briefly introduce why dual cameras are needed in grain sorting and highlight our core quantitative achievements: `56 µs` line-sync lock, `10 Mbps` CRC-protected link, `14/14` passing simulations, and `94.5%` register reduction via hardened BRAM.

---

<!-- SLIDE 3 -->
# Slide 3: Problem Statement and Objectives

### Problem Statement
1. **Strict `56.000 µs` Line Registration:** Front and Rear cameras across the grain chute must trigger on matching spatial slices every `56 µs`; timing drift or dropped pulses misalign Front and Rear views.
2. **Deterministic `5 m` Inter-Board Transfer:** A `63`-bit defect vector, sequence ID (`LINE_ID`), `CRC-16`, and reverse `ACK`/`NACK` reply must finish inside one `56 µs` line cycle alongside `4,096`-pixel readout.
3. **High Resource Cost of Flight Delay:** Grain falls up to `511` lines (`28.616 ms`) before reaching nozzles; a pure flip-flop delay ring uses `34,589` FFs (exceeding smaller devices like `xc7s25` at `118.5%`).
4. **Board Pin Bloat & Safety Hazards:** Raw RTL exposes `216`–`372` signals; un-hardened SPI or un-cleared BRAM risks dropped configuration writes or stale post-reset valve triggers.

### Project Objectives
* Design a lock-step `40.000 MHz` Dual-FPGA synchronization system (`SYNC_DIFF` + `10.000 Mbps` `DATA_DIFF` + `CRC-16-CCITT`).
* Map `4,096` pixels into `63` ejector channels without hardware dividers.
* Compress Rear delay memory with hardened `RAMB36E1` (`ejector_control_bram_v2`) and consolidate pins via `24`-bit SPI (`spi_reg_slave_v2`) while keeping all **`14` core RTL files untouched**.
* Validate `100%` of core and wrapper modules in Xilinx Vivado `2025.1` without fabricating physical PCB results (`HW-01`–`HW-12` tracked transparently as **`PENDING`**).

> **Speaker Notes:** Explain the four core challenges—dual-view alignment, tight `56 µs` RS-485 turnaround, the huge flip-flop footprint of `512 × 63` delay storage, and board/reset safety—and tie each directly to our four engineering objectives.

---

<!-- SLIDE 4 -->
# Slide 4: Existing System vs. Proposed System

| Feature / Aspect | Existing / Baseline Approach | Proposed Dual-FPGA Hardened System |
|---|---|---|
| **Optical Coverage** | Single camera only (occluded back faces missed) or unsynchronized boards | **Opposing Front + Rear cameras** locked every `56.000 µs`; configurable `OR`/`AND`/`FRONT`/`REAR` merge |
| **Inter-Board Link** | Asynchronous UART/interrupt polling without line-locked framing | **Dedicated `SYNC_DIFF` (`200 ns` pulse + `64 µs` watchdog) + `10.000 Mbps` Manchester `DATA_DIFF` + `CRC-16-CCITT`** |
| **Failure Recovery** | Dropped packet corrupts or stalls actuation | **`ACK`/`NACK` handshake + `failsafe_front_zero`** lets Rear view continue safely |
| **Flight Delay Memory (`512 × 63`)** | Golden `ejector_control.v`: flip-flop array (**`34,589` FFs**, **`12,748` LUTs**) | Hardened `ejector_control_bram_v2.v`: **`1 × RAMB36E1`** (**`1,902` FFs**, **`2,814` LUTs**, **`-94.50%` FFs**) + stale-row mask (`v2_stale=0`) |
| **Board Pin Count & SPI** | Raw ports (`216` Front / `372` Rear); legacy SPI v1 drops bit on `10 ns CS_N` hold | **`50` Front / `112` Rear pins** via hardened **`spi_reg_slave_v2`** (CS/SCK race fixed, `<= 2.0 MHz`) |
| **Safety Interlocks** | Basic reset without contact-bounce filtering | **`ASYNC_REG` `ext_input_sync`**: `50 ns` E-stop trip, `1.000 ms` release debounce, `STOP`-drain, `hw_drv_en` |

> **Core Preservation Policy:** All `14` original golden core RTL modules remain completely unmodified; hardened `v2` wrappers and BRAM modules sit separately in `rtl/experimental_p310/`.
>
> **Speaker Notes:** Walk the panel column-by-column through how the proposed architecture upgrades single-view or naive FF-based designs into a compact, fail-safe, board-ready system while keeping the original golden RTL intact as the reference baseline.

---

<!-- SLIDE 5 -->
# Slide 5: Overall System Block Diagram

```mermaid
flowchart LR
    FC["Front Camera 4096 px (HW-04..07 PENDING)"] -->|4-tap x 8b + pix_valid| FRONT
    FRONT -->|cam_line_trig 56 us| FC

    subgraph FRONT["Front FPGA Node (Master: front_board_wrapper_v2)"]
        direction TB
        F_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        F_SW["ext_input_sync (run/ack/test)"]
        F_CORE["front_node_top (Sync Master + Pixel Binner + RS-485 TX)"]
        F_SPI --> F_CORE
        F_SW --> F_CORE
    end

    FRONT -->|"Pair 1: SYNC_DIFF (Unidirectional Timing, 5 m)"| REAR
    FRONT <-->|"Pair 2: DATA_DIFF (Half-Duplex 10 Mbps Manchester + ACK, 5 m)"| REAR

    subgraph REAR["Rear FPGA Node (Slave + Ejectors: rear_board_wrapper_bram_v2)"]
        direction TB
        R_SPI["spi_reg_slave_v2 (Mode-0 <= 2 MHz)"]
        R_SW["ext_input_sync (force_ejector_off 50 ns)"]
        R_CORE["rear_node_top_bram_v2 (Sync Slave + Merger + 1x RAMB36E1 + 63 FSMs)"]
        R_SPI --> R_CORE
        R_SW --> R_CORE
    end

    RC["Rear Camera 4096 px (HW-04..07 PENDING)"] -->|4-tap x 8b + pix_valid| REAR
    REAR -->|cam_line_trig 56 us| RC
    REAR -->|"ejector_out[62:0] + hw_drv_en"| VALVES["63-Ch Solenoid Drivers (HW-10..12 PENDING)"]
```

* **`SYNC_DIFF` (Pair 1):** Carries `ARM`, `LINE_SYNC` (`56.000 µs`), and `STOP` from Front Master to Rear Slave.
* **`DATA_DIFF` (Pair 2):** Transfers Front `63`-bit defect vectors forward and `ACK`/`NACK` status backward at `10.000 Mbps`.
* **External Supervisor & Safety:** Host MCU configures thresholds/delays over SPI (`<= 2.0 MHz`); `hw_drv_en` disables all valves on fault or E-stop.

> **Speaker Notes:** Trace data flow left to right: Front camera triggers every `56 µs`, defects cross Pair 2 while Pair 1 locks Rear timing, Rear camera defects merge with Front defects, delayed vectors enter `1 × RAMB36E1`, and 63 ejector outputs drive the solenoid driver stage under `hw_drv_en` protection.

---

<!-- SLIDE 6 -->
# Slide 6: Front FPGA Architecture and Rice Defect Detection

```mermaid
flowchart LR
    SW["run / ack / test pins"] --> DB["ext_input_sync (1 ms deb)"] --> FSM
    SPI["SPI Mode-0 (0x00..0x0B)"] --> CFG["Config & Status Regs"] --> FSM
    PIX["pix_data_4tap[31:0] + pix_valid"] --> BIN["pixel_binner_63ch (4096 px -> 63 ch)"] --> FSM["front_camera_master + sync_controller (IS_MASTER=1)"]
    FSM --> TRIG["cam_line_trig (56 us)"]
    FSM --> TX["rs485_tx + manchester_enc (10 Mbps)"] --> SYNC_OUT["sync_rs485_txd / data_rs485_txd"]
```

### Front Node Functions (`front_node_top.v` $\rightarrow$ `front_board_wrapper_v2.v`, `50` Pins)
1. **Master Timing (`sync_controller.v`):** At `run_enable`, drives `SYNC_DIFF` HIGH for `400 ns` (`ARM`), then emits `200 ns` LOW trigger pulses every **`2,240` clocks (`56.000 µs`)**, incrementing rolling `line_id[7:0]`. Holding LOW `>= 800 ns` issues `STOP`.
2. **Divider-Free Pixel Binning (`pixel_binner_63ch.v`):** Reads provisional `4-tap × 8-bit` camera data in **`1,024` clocks (`25.600 µs`)**:
   * **Channels `0..61`:** `65` pixels each ($62 \times 65 = 4,030$ px); **Channel `62`:** `66` pixels ($4,096$ px total).
   * Any pixel intensity `>= defect_thresh` sets the corresponding bit in the `63`-bit defect vector (`defect_vec_63b`).
3. **Master Link Control (`front_camera_master.v`):** Watches camera timeout (`37.5 µs`) and ACK timeout (`10.0 µs`); asserts `link_fault` after **`MAX_CONSEC_ERR = 8`** consecutive link errors.

> **Key Term — `4-Tap` Pixel Bus:** Delivers `4` adjacent `8`-bit pixels per `40 MHz` clock cycle (`32` bits/clk), finishing a `4,096`-pixel scan in `25.6 µs` instead of `102.4 µs` (`1-tap`), leaving bandwidth for RS-485 transfer.
>
> **Speaker Notes:** Explain how the Front FPGA acts as the heartbeat of the sorter—triggering both cameras, performing divider-free defect binning across 63 spatial channels in `25.6 µs`, and monitoring link health via hardware timeouts.

---

<!-- SLIDE 7 -->
# Slide 7: Rear FPGA Architecture and 63-Channel Ejector Control

```mermaid
flowchart LR
    SYNC_IN["sync_rs485_rxd"] --> SLV_SYNC["sync_controller (IS_MASTER=0, 64 us WDT)"] --> MERGE
    DATA_RX["data_rs485_rxd"] --> RX["rs485_rx + rear_camera_slave"] --> MERGE["data_buffer_63b (OR/AND/FRONT/REAR)"]
    RPIX["Rear 4-tap Pixels"] --> RBIN["pixel_binner_63ch"] --> MERGE
    MERGE --> DELAY["ejector_control_bram_v2 (512 x 63 RAMB36E1)"] --> VALVES["63 Parallel Valve FSMs -> ejector_out[62:0]"]
    ESTOP["force_ejector_off (50 ns trip)"] --> VALVES
```

### Rear Node Functions (`rear_node_top_bram_v2.v` $\rightarrow$ `rear_board_wrapper_bram_v2.v`, `112` Pins)
1. **Slave Sync & Watchdog (`sync_controller.v`):** `2-FF` synchronizer + glitch filter locks to `200 ns` `LINE_SYNC` pulses; missing sync for **`> 64.000 µs` (`2,560` clks)** raises `sync_lost_err` and drops `hw_drv_en`.
2. **Dual-View Merging (`data_buffer_63b.v`):** Pairs validated Front frame with local Rear binned vector at `line_end_pulse` (`55.600 µs`). Supports `OR`, `AND`, `FRONT`, `REAR`, plus `failsafe_front_zero` if a Front packet fails CRC.
3. **`63`-Channel Trajectory Delay & Actuation (`ejector_control_bram_v2.v`):**
   * **Flight Delay:** Programmable **`0..511` lines (`0` to `28.616 ms`)** matching kernel free-fall time to nozzle position.
   * **Pneumatic Valve FSMs (`63` Parallel Channels):** Default ON **`125` lines (`7.000 ms`, spec `>= 6 ms`)** + OFF recovery guard **`90` lines (`5.040 ms`, spec `>= 5 ms`)**.
   * **Autonomous `STOP`-Drain:** Free-running `56 µs` tick empties active valve timers after `STOP` so no air valve sticks open.

> **Speaker Notes:** Walk through how the Rear FPGA locks onto `SYNC_DIFF`, merges Front and Rear inspection maps at `line_end_pulse`, holds each line across the grain free-fall window (`0..28.616 ms`), and guarantees every nozzle completes its `7 ms` pulse and closes cleanly even on machine `STOP`.

---

<!-- SLIDE 8 -->
# Slide 8: RS-485 Communication, BRAM Optimization, and Safety Features

### 1. Deterministic RS-485 Link (`5 m`, `10.000 Mbps` Manchester + CRC-16)
* **Manchester Encoding (`manchester_enc.v` / `manchester_dec.v`):** Self-clocking IEEE 802.3 code (`50 ns` half-bit at `40 MHz`) with `0xFE` preamble lock and `4×` oversampling (`[3..5]` clock edge window) eliminating DC drift on long cables.
* **Frame Timing Budget (`<= 56 µs`):** Readout (`25.6 µs`) + Forward packet (`104–152` bits = `10.4–15.2 µs`) + `250 ns` turnaround + Reverse `ACK`/`NACK` (`48` bits = `4.8 µs`) + `100 ns` `DE` guards $\approx$ **`43–47 µs`** (retaining **`~9–13 µs` margin**).
* **`CRC-16-CCITT` (`0x1021`):** Zero-residual check guarantees corrupted frames are rejected and flagged via `NACK` (`4'h5`).

### 2. Hardened BRAM Optimization (`ejector_control_bram_v2.v`)
* Replaces `32,256` flip-flops with **`1 × RAMB36E1`** (`SDP`, `72b` width): **`-94.50%` FFs** and **`-77.93%` LUTs** in Rear core.
* **Reset Safety Fix:** Gates write enable by `(rst_n && decision_valid)` and uses a `10`-bit `valid_fill_cnt` tracker to mask unread BRAM rows after reset (`v2_stale = 0` vs. `orig_stale = 6` on golden ring).

### 3. SPI Hardening & Multi-Layer E-Stop (`spi_reg_slave_v2.v`, `ext_input_sync.v`)
* **`CS_N` Hold Race Fix:** `frame_reset = cs_sync[1] && !sck_rising` preserves bit `23` even with `10 ns CS_N` hold (`v2=01fe` vs. legacy dropped `00a5`), plus `frame_done` saturation (`SCK <= 2.0 MHz` provisional).
* **Asymmetric Safety Filter:** `force_ejector_off` trips in **`50 ns`** (`2-FF` `ASYNC_REG`), debounces release for **`1.000 ms`**, and controls registered `hw_drv_en` (to be hardware-ANDed externally with an NC E-stop loop).

> **Key Terms:** **Manchester Encoding** embeds clock edges inside every bit transition; **CRC-16-CCITT** appends a 16-bit polynomial checksum to catch transmission bit flips; **BRAM (`RAMB36E1`)** is dedicated FPGA on-chip SRAM memory blocks.
>
> **Speaker Notes:** Emphasize the three reliability pillars proven in Phase 3.10: tight RS-485 cycle budgeting, BRAM safety fixes preventing post-reset false valve triggers, and fixing the subtle `10 ns CS_N` SPI race condition.

---

<!-- SLIDE 9 -->
# Slide 9: Simulation Results and Vivado Synthesis Results

### Vivado Simulator (`xsim v2025.1.0`) — `14 / 14` Testbenches PASSED (`0` Failures)
* **Core RTL Suite (`10 / 10` PASS, `CORE_EXIT_CODE=0`):** `tb_crc16_ccitt`, `tb_manchester`, `tb_rs485_link`, `tb_sync_controller`, `tb_pixel_binner_63ch`, `tb_data_buffer_63b`, `tb_ejector_control`, `tb_front_camera_master`, `tb_rear_camera_slave`, and `tb_rice_sorter_top` (CRC fault fallback + `STOP`-drain).
* **Phase 3.10 Hardening & BRAM Suite (`4 / 4` PASS, `TB_EXIT=0`):**
  * `tb_spi_and_safety_audit`: Verified `2 MHz` R/W (`187 ns` MISO setup), `4 MHz` (`63 ns`), and `10 ns CS_N` hold fix (`v2=01fe` vs. legacy `00a5`).
  * `tb_ejector_bram_equiv`: `0` mismatches across `28,628`-cycle golden sweep (`53,570` total cycles) + post-reset audit (`v2_stale=0` vs. `orig_stale=6`).
  * `tb_wrapper_and_spi` & `tb_dual_fpga_bram_wrapper`: End-to-end dual-wrapper SPI, E-stop, `STOP`-drain & CRC fault (`rx_ok=5`, `rx_err=1`).

### Vivado `2025.1` Out-of-Context (OOC) Synthesis (`xc7a50tfgg484-1`, `40.000 MHz`)

| Synthesized Module | Slice LUTs (`32,600`) | Slice FFs (`65,200`) | `RAMB36E1` | OOC WNS (`25 ns`) | OOC WHS | Errors / Crit |
|---|---:|---:|---:|---:|---:|---:|
| `front_board_wrapper_v2` | `937` (`2.87%`) | `904` (`1.39%`) | `0` | **`+18.879 ns`** | `+0.014 ns` | `0 / 0` |
| `rear_node_top` *(Golden FF)* | `12,748` (`39.10%`) | `34,589` (`53.05%`) | `0` | `+17.528 ns` | `+0.258 ns` | `0 / 0` |
| `rear_node_top_bram_v2` | `2,814` (`8.63%`) | `1,902` (`2.92%`) | **`1`** | **`+19.184 ns`** | `+0.258 ns` | `0 / 0` |
| `rear_board_wrapper_bram_v2` | `2,918` (`8.95%`) | `2,020` (`3.10%`) | **`1`** | **`+18.944 ns`** | `+0.014 ns` | `0 / 0` |

> **Scope Note:** Timing (`WNS` = **Worst Negative Slack**, positive timing margin before the `25.000 ns` clock period) and resource counts come from **Out-of-Context (OOC) synthesis** (`0` pins locked). Full Vivado `place_design`/`route_design` timing closure and **physical FPGA hardware testing remain `PENDING`**.
>
> **Speaker Notes:** Present the `14/14` passing simulation count and highlight the massive Flip-Flop savings (`34,589` down to `1,902`) and positive `+18.88 ns` / `+18.94 ns` OOC slack at `40 MHz`, while explicitly reminding evaluators that OOC synthesis is pre-layout and physical board testing is pending.

---

<!-- SLIDE 10 -->
# Slide 10: Conclusion, Limitations, and Future Scope

### Conclusion
* Successfully designed and verified a deterministic **Dual-FPGA rice sorter architecture** operating at `40.000 MHz` (`56.000 µs` scan line) with `10.000 Mbps` Manchester RS-485 communication and `63`-channel ejector control.
* Achieved **`14 / 14` passing Vivado `xsim` testbenches**, **`0`-error OOC synthesis**, and a **`94.50%` Rear register reduction** (`1 × RAMB36E1`) while keeping all **`14` original core RTL modules completely untouched**.

### Limitations *(Honest Scope Boundaries)*
* **Physical Hardware & P&R Implementation `PENDING`:** Open specifications **`HW-01`–`HW-12`** (final FPGA board/part & package pins, bank `VCCO`, camera PHY/`pclk`, RS-485 transceiver/connectors, and `12/24 VDC` solenoid/PSU BOM) are not yet finalized; all `.xdc` `PACKAGE_PIN` lines remain unassigned.
* **Simulation Stimulus Assumptions:** Verified against behavioral `4-tap × 8-bit @ 40 MHz` camera models and modeled cable faults; real transceiver delays and inductive solenoid transients are untested on physical PCBs.

### Future Scope
1. Finalize **`HW-01`–`HW-12`** component selections (`XC7S50` or `XC7A50T` confirmed feasible) and complete PCB schematic/layout.
2. Lock `.xdc` `PACKAGE_PIN` and I/O timing constraints, run full Vivado **`opt_design` / `place_design` / `route_design`** bitstream closure, and add an async camera `pclk` FIFO if needed.
3. Conduct physical bench verification: `5 m` `10.000 Mbps` RS-485 oscilloscope eye diagrams, `63`-nozzle solenoid flyback/thermal tests, and hardwired NC emergency-stop validation.

> **Speaker Notes:** Conclude clearly: our RTL design, BRAM optimization, SPI safety hardening, and Vivado `2025.1` verification are complete and submission-ready, while physical hardware selection, PCB bring-up, and bench tests remain cleanly scoped as future prototyping steps.
