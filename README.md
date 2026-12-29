# Dual-FPGA rice sorter

Two line-scan cameras view the same stream of rice from opposite sides. The Verilog design synchronizes the cameras, groups each 4,096-pixel line into 63 regions and times the corresponding pneumatic ejector signals.

The design runs at 40 MHz with a 56 µs scan period. The front FPGA sends a defect mask to the rear FPGA over a 10 Mbps Manchester-encoded RS-485 link. The receiver checks each frame with CRC-16 CCITT. The rear FPGA combines both views and applies a programmable delay so each pulse coincides with the grain reaching the ejector.

## Verification

The [saved XSim log](reports/phase3_11_final_simulation.log) records **14 of 14 testbenches passing** in Vivado 2025.1. Ten cover the core design and four cover the experimental wrappers, SPI and block RAM. The [system test](sim/tb_rice_sorter_top.v) injects a corrupt frame, interrupts the data link and checks recovery. In the tested fallback mode the rear node keeps using its own camera data.

| Result from the rear-node build | Reported value |
| --- | --- |
| Target FPGA | xc7a50tfgg484-1 |
| Clock period | 25 ns |
| Worst setup / hold slack | +8.542 ns / +0.016 ns |
| LUTs / registers | 12,597 / 34,607 |
| Block RAM tiles | 0 in this build |

See the [timing report](reports/rear/rear_timing.rpt), [resource report](reports/rear/rear_utilization.rpt) and [experimental BRAM implementation](rtl/experimental_p310/). The experimental results describe separate designs.

**Hardware status** — Physical testing is pending. The [routed design checks](reports/rear/rear_node_hw_drc_routed.rpt) report missing pin locations and I/O standards for all 212 ports. Timing also lacks 77 input delays and 134 output delays. Confirm the board pinout, voltage standards and interface timing before generating a hardware image. The repository omits the unvalidated test bitstream.

## Open the project

1. Clone the repository and open [vivado/rice_sorrter_sim.xpr](vivado/rice_sorrter_sim.xpr) in Vivado 2025.1. The original project spelling is preserved. File references are relative to the checkout.
2. Select the simulation top `tb_rice_sorter_top` and run behavioral simulation to completion. The expected final message is `TB_RICE_SORTER_TOP: ALL SYSTEM TESTS PASSED`.
3. For the rear-node build, the design top is `rear_node_hw` and the active constraint set is `rear_constrs`. Its clock constraint alone is insufficient for a physical board.

On Windows, run the ten core testbenches from the repository root with PowerShell. Check the Vivado installation path in [the script](scripts/run_all_sims.ps1) first.

```powershell
.\scripts\run_all_sims.ps1
```

## Repository guide

| Folder | Contents |
| --- | --- |
| [rtl](rtl/) | Shared logic, front and rear controllers, simulation harness, board wrappers and experiments |
| [sim](sim/) and [sim_exp](sim_exp/) | Core and additional testbenches |
| [vivado](vivado/) | Project, waveform layout, rear hardware wrapper and timing files |
| [constraints](constraints/) and [scripts](scripts/) | Provisional constraints and project creation scripts |
| [reports](reports/) | Simulation logs, synthesis evidence and rear implementation reports |
| [hardware](hardware/) | Camera interfaces, communication, valve drivers and power design notes |
| [documentation](documentation/) | [Architecture](documentation/FINAL_SYSTEM_ARCHITECTURE.md), [verification](documentation/FINAL_VERIFICATION_REPORT.md), [report](documentation/FINAL_PROJECT_REPORT.md) and [presentation](documentation/FINAL_PROJECT_PRESENTATION.md) |

The original [project overview](documentation/PROJECT_OVERVIEW.md) and phase reports record the design at different milestones. The rear-node routing reports came later. Machine-specific file paths have been normalized and generated work directories are excluded.
