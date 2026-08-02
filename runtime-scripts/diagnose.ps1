[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
$bench = Join-Path $PSScriptRoot "llama-bench.exe"

Write-Host "=== NVIDIA GPU ==="
& nvidia-smi --query-gpu=name,driver_version,memory.total,memory.free,compute_cap --format=csv,noheader

Write-Host "`n=== llama.cpp devices ==="
& $bench --list-devices

Write-Host "`n=== LAN IPv4 addresses ==="
Get-NetIPAddress -AddressFamily IPv4 -AddressState Preferred |
    Where-Object { $_.IPAddress -notlike "127.*" -and $_.IPAddress -notlike "169.254.*" } |
    Select-Object InterfaceAlias, IPAddress, PrefixLength |
    Format-Table -AutoSize
