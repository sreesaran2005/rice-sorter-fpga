# FPGA Wrapper & RTL Interface Specification (Phase 3.8)

**Project:** Rice Sorting Machine Dual-FPGA System  
**Modules Specified:** `front_board_wrapper.v`, `rear_board_wrapper.v`, `spi_reg_slave.v` (wrapping untouched `front_node_top.v` & `rear_node_top.v`)  
**Tools Used:** Google Antigravity AI + Xilinx Vivado (`2025.1`) + Vivado Simulator (`xsim`) ONLY  
**Date:** 2026-12-02  
**Status:** **PROVISIONAL INTEGRATION SPECIFICATION — CORE RTL UNTOUCHED**

---

## 1. Complete RTL Port-Bit Reconciliation (Task 1)

Every top-level port across `front_node_top.v`, `rear_node_top.v`, and `rice_sorter_top.v` was directly audited bit-by-bit from RTL source:

| Module | Direction | Complete Port Inventory (`Exact Name : Width`) | Exact Bit Total |
|---|---|---|---|
| **`front_node_top`** ([front_node_top.v](../rtl/front/front_node_top.v)) | **IN (`161`)** | `clk_40m`:1, `rst_n`:1, `run_enable`:1, `ack_enable`:1, `test_mode`:1, `exp_cnt_cfg`:2, `defect_thresh`:8, `pix_valid`:1, `pix_data_4tap`:32, `ext_data_valid`:1, `ext_defect_63b`:63, `ext_exp_data`:48, `data_rs485_rxd`:1 | **`161` IN** (`49` excl. `ext_*`) |
| | **OUT (`55`)** | `cam_line_trig`:1, `sync_rs485_txd`:1, `data_rs485_txd`:1, `data_rs485_dir`:1, `sync_running`:1, `link_ok`:1, `link_fault`:1, `tx_frame_cnt`:16, `ack_ok_cnt`:16, `ack_err_cnt`:16 | **`55` OUT** (`7` excl. counters) |
| | **TOTAL** | `161 + 55` | **`216` raw bits** |
| **`rear_node_top`** ([rear_node_top.v](../rtl/rear/rear_node_top.v)) | **IN (`190`)** | `clk_40m`:1, `rst_n`:1, `merge_mode`:2, `failsafe_front_zero`:1, `force_ejector_off`:1, `defect_thresh`:8, `flight_delay_lines`:9, `pulse_on_lines`:10, `close_guard_lines`:10, `pix_valid`:1, `pix_data_4tap`:32, `ext_data_valid`:1, `ext_defect_63b`:63, `ext_exp_data`:48, `sync_rs485_rxd`:1, `data_rs485_rxd`:1 | **`190` IN** (`78` excl. `ext_*`) |
| | **OUT (`182`)** | `cam_line_trig`:1, `data_rs485_txd`:1, `data_rs485_dir`:1, `ejector_out`:63, `ejector_update_pulse`:1, `sync_running`:1, `sync_lost_err`:1, `comm_ok`:1, `merged_defect_lat`:63, `merged_valid`:1, `rx_ok_cnt`:16, `rx_err_cnt`:16, `rx_timeout_cnt`:16 | **`182` OUT** (`69` excl. debug/cnts) |
| | **TOTAL** | `190 + 182` | **`372` raw bits** |
| **`rice_sorter_top`** *(Simulation Only)* ([rice_sorter_top.v](../rtl/top/rice_sorter_top.v)) | **IN (`341`)** | `front_clk_40m`:1, `rear_clk_40m`:1, `rst_n`:1, `run_enable`:1, `ack_enable`:1, `exp_cnt_cfg`:2, `merge_mode`:2, `failsafe_front_zero`:1, `force_ejector_off`:1, `flight_delay_lines`:9, `pulse_on_lines`:10, `close_guard_lines`:10, `defect_thresh`:8, `front_pix_valid`:1, `front_pix_data_4tap`:32, `front_ext_valid`:1, `front_ext_defect_63b`:63, `front_ext_exp_data`:48, `rear_pix_valid`:1, `rear_pix_data_4tap`:32, `rear_ext_valid`:1, `rear_ext_defect_63b`:63, `rear_ext_exp_data`:48, `inj_break_sync_link`:1, `inj_break_data_link`:1, `inj_corrupt_data_bit`:1 | **`341` IN** |
| | **OUT (`216`)** | `front_cam_trig`:1, `rear_cam_trig`:1, `ejector_out`:63, `ejector_update_pulse`:1, `merged_defect_lat`:63, `merged_valid`:1, `front_sync_running`:1, `rear_sync_running`:1, `front_link_ok`:1, `front_link_fault`:1, `rear_comm_ok`:1, `rear_sync_lost_err`:1, `front_ack_ok_cnt`:16, `front_ack_err_cnt`:16, `rear_rx_ok_cnt`:16, `rear_rx_err_cnt`:16, `rear_rx_timeout_cnt`:16 | **`216` OUT** |
| | **TOTAL** | `341 + 216` | **`557` raw bits** |

### Reconciliation With Previous Phase 3.3, 3.4, and 3.7 Reports

| Historical Document | Previously Reported Number | Exact Verified Value | Discrepancy Identified |
|---|---|---|---|
| **Phase 3.3** ([front_fpga_hardware_architecture.md](front_fpga/front_fpga_hardware_architecture.md), line `199`) | `11` fixed pins + `34` camera = `45` minimal pins | `216` raw bits (`50` physical pins with `ack_enable`, `test_mode` + `4`-pin SPI wrapper) | Phase 3.3 counted only physical minimal pins and omitted `ack_enable`, `test_mode`, `exp_cnt_cfg`, `defect_thresh`, `ext_*`, and counters. |
| **Phase 3.4** ([rear_fpga_hardware_architecture.md](rear_fpga/rear_fpga_hardware_architecture.md), lines `108–109`) | **`"Inputs (79 bits)"`**, **`"Outputs (185 bits)"`** | **`190` Inputs**, **`182` Outputs** (`372` raw total) | **Two arithmetic errors corrected:** (1) `ext_defect_63b` (`63`) + `ext_exp_data` (`48`) were listed in bullets but dropped from the sum (`190 - 112 = 78`, plus `+1` off-by-one = `79`); (2) output sum `185` was `+3` too high vs. actual `182`. |
| **Phase 3.4 I/O List** ([rear_fpga_io_list.md](rear_fpga/rear_fpga_io_list.md), line `27`) | `107` physical signal pins | `107` core pins (`+1` `hw_drv_en` `+4` SPI = **`112` wrapper pins**) | Core minimum pin arithmetic (`2 + 4 + 34 + 63 + 4 = 107`) was exact; Phase 3.8 adds `hw_drv_en` (`1`) + `SPI` (`4`) = `112`. |
| **Phase 3.7** ([hardware_interface_consistency_report.md](../documentation/hardware_interface_consistency_report.md)) | `216` Front / `372` Rear raw bits | **`216` Front / `372` Rear** | **Exact match.** Wrapper implementations in Phase 3.8 formalize `50` Front & `112` Rear physical I/O pins. |

---

## 2. Classification of Physical vs. Internal vs. Sim-Only Signals

| Category | Front Wrapper (`front_board_wrapper`) | Rear Wrapper (`rear_board_wrapper`) | Disposition |
|---|---|---|---|
| **Physical FPGA I/O** (`50` Front / `112` Rear) | `clk_40m`, `rst_n` (`2`); `run/ack/test_pin` (`3`); `pix_data_4tap`, `pix_valid`, `cam_line_trig` (`34`); `sync_rs485_txd`, `data_rs485_*` (`4`); `sync_running`, `link_ok`, `link_fault` (`3`); `spi_*` (`4`) | `clk_40m`, `rst_n` (`2`); `force_ejector_off`, `hw_drv_en` (`2`); `pix_data_4tap`, `pix_valid`, `cam_line_trig` (`34`); `sync_rs485_rxd`, `data_rs485_*` (`4`); `ejector_out[62:0]` (`63`); `sync_running`, `sync_lost_err`, `comm_ok` (`3`); `spi_*` (`4`) | Routed to physical package banks in Phase 3.8 provisional XDC templates (`PACKAGE_PIN` stays `PENDING HW-01`) |
| **Internal Wrapper Signals** | `eff_run_en`, `eff_ack_en`, `eff_test_mode`, `ext_* = 0` (`USE_PIXEL_BINNER=1`), `reg_we/addr/wdata/rdata` | `ext_* = 0` (`USE_PIXEL_BINNER=1`), `hw_drv_en` safety gating, `reg_we/addr/wdata/rdata` | Internal FPGA fabric routing (`0` pins consumed) |
| **Configuration Registers** | `cfg_spi_override`, `cfg_soft_run_en`, `cfg_soft_ack_en`, `cfg_soft_test_mode`, `cfg_defect_thresh[7:0]` (def `100`), `cfg_exp_cnt[1:0]` (def `1`) | `cfg_merge_mode[1:0]` (def `00`), `cfg_failsafe_front_zero` (def `0`), `cfg_soft_force_off` (def `0`), `cfg_defect_thresh[7:0]` (def `100`), `cfg_flight_delay_lines[8:0]` (def `0`), `cfg_pulse_on_lines[9:0]` (def `125`), `cfg_close_guard_lines[9:0]` (def `90`) | Stored in synchronous `40 MHz` SPI register bank ([spi_reg_slave.v](../rtl/wrappers/spi_reg_slave.v)) |
| **Debug & Telemetry Signals** | `tx_frame_cnt[15:0]`, `ack_ok_cnt[15:0]`, `ack_err_cnt[15:0]` (`48` bits); internal `cam_timeout_cnt` | `rx_ok_cnt[15:0]`, `rx_err_cnt[15:0]`, `rx_timeout_cnt[15:0]` (`48` bits), `merged_defect_snap[62:0]` (`63` bits), `update_seen_flag` (`W1C`), `ejector_update_pulse` | Readable via SPI telemetry registers and/or Vivado ILA over JTAG (`0` dedicated user pins) |
| **Simulation-Only Signals** | `rice_sorter_top`: `front_clk_40m`, `rear_clk_40m`, `inj_break_sync_link`, `inj_break_data_link`, `inj_corrupt_data_bit`, behavioral bus muxes | Same simulation harness wires in `rice_sorter_top.v` | Excluded from synthesis TCL scripts (`create_front_project.tcl`, `create_rear_project.tcl`) |

---

## 3. Single-Clock SPI Register Map (`spi_reg_slave.v`)

Protocol: **SPI Mode 0** (`CPOL=0`, `CPHA=0`, `SCK ≤ 4 MHz`, 2-FF/3-FF oversampled in `clk_40m` domain — zero async CDC risk), fixed **24-bit frame**: `{rw_bit[23], 1'b0, addr[5:0], data[15:0]}` (`rw_bit = 1` write, `0` read).

| Node | Addr | R/W | Reset Default | Bit Mapping & Function |
|---|---|---|---|---|
| **Front** | `0x00` | `R/W` | `0x0004` | `[0]` `cfg_spi_override`, `[1]` `cfg_soft_run_en` (still AND-gated by `run_enable_pin`), `[2]` `cfg_soft_ack_en`, `[3]` `cfg_soft_test_mode` |
| **Front** | `0x01` | `R/W` | `0x0164` | `[7:0]` `cfg_defect_thresh` (`100` default), `[9:8]` `cfg_exp_cnt` (`1` = `16b` `defect_pix_cnt`) |
| **Front** | `0x08` | `RO` | live | `[0]` `sync_running`, `[1]` `link_ok`, `[2]` `link_fault` |
| **Front** | `0x09`–`0x0B` | `RO` | `0x0000` | `0x09`: `tx_frame_cnt`, `0x0A`: `ack_ok_cnt`, `0x0B`: `ack_err_cnt` |
| **Rear** | `0x00` | `R/W` | `0x0000` | `[1:0]` `cfg_merge_mode` (`00:OR`), `[2]` `cfg_failsafe_front_zero`, `[3]` `cfg_soft_force_off`, `[4]` W1C clear `update_seen_flag` *(read on bit `[4]`)* |
| **Rear** | `0x01` | `R/W` | `0x0064` | `[7:0]` `cfg_defect_thresh` (`100` default) |
| **Rear** | `0x02` | `R/W` | `0x0000` | `[8:0]` `cfg_flight_delay_lines` (`0..511` × `56 µs` max `28.616 ms`) |
| **Rear** | `0x03` | `R/W` | `0x007D` | `[9:0]` `cfg_pulse_on_lines` (`125` lines = `7.000 ms` default) |
| **Rear** | `0x04` | `R/W` | `0x005A` | `[9:0]` `cfg_close_guard_lines` (`90` lines = `5.040 ms` default) |
| **Rear** | `0x08` | `RO` | live | `[0]` `sync_running`, `[1]` `sync_lost_err`, `[2]` `comm_ok`, `[3]` `force_ejector_off`, `[4]` `hw_drv_en` |
| **Rear** | `0x09`–`0x0B` | `RO` | `0x0000` | `0x09`: `rx_ok_cnt`, `0x0A`: `rx_err_cnt`, `0x0B`: `rx_timeout_cnt` |
| **Rear** | `0x0C`–`0x0F` | `RO` | `0x0000` | `0x0C..0x0F`: `63`-bit snapshot `merged_defect_snap[62:0]` (`16b` slices) |

---

## 4. Wrapper Integration Diagram (Editable Mermaid)

```mermaid
flowchart LR
    subgraph WRAP["Board Wrapper Boundary (Front: 50 Pins | Rear: 112 Pins)"]
        SPI_PINS["4-Wire SPI Pins<br/>(cs_n, sck, mosi, miso <= 4 MHz)"] --> SLV["spi_reg_slave<br/>(2-FF Oversampled @ clk_40m)"]
        SLV <-->|"R/W Regs & Telemetry"| CORE
        HW_CTRL["HW Pins<br/>(clk_40m, rst_n, E-stop/run, LEDs)"] <--> CORE["Untouched RTL Core<br/>(front_node_top / rear_node_top)"]
        CAM["Camera Pins<br/>(pix_data_4tap[31:0], pix_valid, trig)"] <--> CORE
        RS["RS-485 Pins<br/>(sync_rs485_*, data_rs485_*)"] <--> CORE
        CORE -->|"Rear Only: 63 ch"| EJ["ejector_out[62:0] + hw_drv_en"]
    end
```
