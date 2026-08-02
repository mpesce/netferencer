[CmdletBinding()]
param(
    [string]$BindAddress = "0.0.0.0",
    [ValidateRange(1, 65535)]
    [int]$Port = 50052,
    [string]$Device = "CUDA0",
    [switch]$NoCache
)

$ErrorActionPreference = "Stop"
$exe = Join-Path $PSScriptRoot "ggml-rpc-server.exe"
if (-not (Test-Path $exe)) { throw "ggml-rpc-server.exe was not found beside this script" }

if ($BindAddress -eq "0.0.0.0") {
    Write-Warning "RPC is unauthenticated and unencrypted. Keep TCP $Port restricted to your private LAN."
}

$arguments = @("-H", $BindAddress, "-p", $Port, "-d", $Device)
if (-not $NoCache) { $arguments += "-c" }

Write-Host "Starting RPC worker on ${BindAddress}:$Port using $Device"
& $exe @arguments
exit $LASTEXITCODE
