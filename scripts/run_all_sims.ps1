$ErrorActionPreference = "Stop"
$vivadoBin = "C:\Xilinx\2025.1\Vivado\bin"
$root = Split-Path -Parent $PSScriptRoot
$simWork = Join-Path $root "sim_work"

New-Item -ItemType Directory -Force -Path $simWork | Out-Null

$files = Get-ChildItem -Path `
    (Join-Path $root "rtl\common\*.v"), `
    (Join-Path $root "rtl\front\*.v"), `
    (Join-Path $root "rtl\rear\*.v"), `
    (Join-Path $root "rtl\top\*.v"), `
    (Join-Path $root "sim\*.v") | ForEach-Object { "verilog work `"$($_.FullName)`"" }

Set-Content -Path (Join-Path $simWork "sim.prj") -Value $files

Push-Location $simWork
try {
    & "$vivadoBin\xvlog.bat" -prj sim.prj
    if ($LASTEXITCODE -ne 0) { throw "xvlog failed" }

    $tbs = @(
        "tb_crc16_ccitt",
        "tb_manchester",
        "tb_rs485_link",
        "tb_sync_controller",
        "tb_pixel_binner_63ch",
        "tb_data_buffer_63b",
        "tb_ejector_control",
        "tb_front_camera_master",
        "tb_rear_camera_slave",
        "tb_rice_sorter_top"
    )

    foreach ($tb in $tbs) {
        Write-Host "`n==================== $tb ===================="
        & "$vivadoBin\xelab.bat" "work.$tb" -s "sim_$tb" --relax
        if ($LASTEXITCODE -ne 0) { throw "xelab failed for $tb" }
        & "$vivadoBin\xsim.bat" "sim_$tb" -runall
        if ($LASTEXITCODE -ne 0) { throw "xsim failed for $tb" }
    }
    Write-Host "`nALL 10 VIVADO TESTBENCHES COMPLETED."
} finally {
    Pop-Location
}
