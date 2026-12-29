# Rear FPGA BRAM Resource Comparison Report (Phase 3.9)

**Synthesis Tool:** Xilinx Vivado `v2025.1` (`Build 6140274`, Out-of-Context Benchmark `xc7a50tfgg484-1`)  
**Synthesis Log:** [phase3_9_vivado_synthesis.log](../../reports/phase3_9_vivado_synthesis.log)  
**Date:** 2026-12-03

---

## 1. Vivado 2025.1 Resource Comparison (`A` vs. `B` vs. `C`)

All values below are directly extracted from `report_utilization` and `get_cells -filter {REF_NAME =~ *RAMB*}` in [phase3_9_vivado_synthesis.log](../../reports/phase3_9_vivado_synthesis.log) (`0` errors, `0` critical warnings):

| Metric | **A. Original Rear Core** (`rear_node_top`) | **B. Experimental BRAM Core** (`rear_node_top_bram_exp`) | **C. Experimental BRAM Wrapper** (`rear_board_wrapper_bram_exp`) | **Savings (`A` $\rightarrow$ `B`)** |
|---|---|---|---|---|
| **Slice LUTs** | `12,748` (`39.10%`) | **`2,678`** (`8.21%`) | **`2,764`** (`8.48%`) | **`-10,070` (`-79.0%`)** |
| **Slice Registers (FFs)** | `34,589` (`53.05%`) | **`1,891`** (`2.90%`) | **`1,989`** (`3.05%`) | **`-32,698` (`-94.5%`)** |
| `FDRE` (Sync Reset FFs) | `32,256` | **`0`** | **`0`** | **`-32,256` (`-100%`)** |
| `FDCE` / `FDPE` | `2,282` / `51` | `1,840` / `51` | `1,923` / `66` | `-442` / `0` |
| **MUXF7 / MUXF8** | `4,088` / `1,628` | **`0`** / **`0`** | `15` / `0` | **`-4,088` / `-1,628`** |
| **Block RAM Tiles** | `0` (`0%`) | **`1` (`1.33%`)** | **`1` (`1.33%`)** | **`+1 × RAMB36E1`** |
| **DSP48E1** | `0` | `0` | `0` | `0` |
| **SPI Wrapper Overhead (`B` $\rightarrow$ `C`)** | *(Phase 3.8 FF wrapper: `12,571` LUT / `34,763` FF)* | `—` | `+86` LUTs, `+98` FFs, `+15` F7 | Negligible (`< 0.3%`) |

---

## 2. Verified `RAMB36E1` Primitive Properties (`Vivado 2025.1`)

Direct cell property inspection (`lines 1996–2007` and `3288–3299` of [phase3_9_vivado_synthesis.log](../../reports/phase3_9_vivado_synthesis.log)):

| Property | Inspected Value (`u_ejector_ctrl/delay_mem_reg`) | Engineering Meaning |
|---|---|---|
| `REF_NAME` | **`RAMB36E1`** (`BRAM_CELL_COUNT = 1`) | Packed into **1** `36 Kb` Block RAM tile (`0` `RAMB18E1` needed) |
| `RAM_MODE` | **`SDP`** | True Simple Dual-Port (`PORT A` read, `PORT B` write) |
| `READ_WIDTH_A` / `WRITE_WIDTH_B` | **`72`** / **`72`** | `512 × 72` native configuration holds `512 × 63` bits (`9` bits spare) |
| `WRITE_MODE_A` / `WRITE_MODE_B` | `READ_FIRST` / `READ_FIRST` | Non-colliding (`wr_ptr != rd_ptr` whenever `delay > 0`; `delay == 0` bypassed) |
| `DOA_REG` / `DOB_REG` | **`0`** / **`0`** | No optional output register stage added $\rightarrow$ exact `1`-clk latency |

---

## 3. Impact on Candidate Device Headroom (Unselected `HW-01`)

```mermaid
xychart-beta
    title "Rear FPGA Utilization on 32.6k LUT / 65.2k FF Class Device (%)"
    x-axis ["Slice LUTs %", "Slice FFs %", "F7 Muxes %", "Block RAM %"]
    y-axis "Utilization (%)" 0 --> 60
    bar [39.10, 53.05, 25.08, 0.00]
    bar [8.48, 3.05, 0.09, 1.33]
```

*(Series 1 = Original FF `rear_node_top`; Series 2 = Experimental BRAM Wrapper `rear_board_wrapper_bram_exp`)*

* Eliminating `32,256 FDRE` + `5,716 MUXFx` reduces routing congestion dramatically and expands free logic headroom above `91%` LUTs and `96%` FFs even on smaller candidate parts (`XC7A35T`, `XC7S50`, `XC7A50T`).
* **Disclaimer:** Numbers above are **OOC synthesized** on `xc7a50tfgg484-1` (`-1`). Final part selection remains `PENDING HW-01..HW-03`.
