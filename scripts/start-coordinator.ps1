[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ModelPath,
    [Parameter(Mandatory)]
    [string[]]$RpcServers,
    [ValidateRange(256, 1048576)]
    [int]$ContextSize = 4096,
    [ValidateRange(1, 64)]
    [int]$Parallel = 1,
    [ValidateSet("f32", "f16", "bf16", "q8_0", "q4_0", "q4_1", "iq4_nl", "q5_0", "q5_1")]
    [string]$CacheTypeK = "f16",
    [ValidateSet("f32", "f16", "bf16", "q8_0", "q4_0", "q4_1", "iq4_nl", "q5_0", "q5_1")]
    [string]$CacheTypeV = "f16",
    [ValidateSet("auto", "on", "off")]
    [string]$FlashAttention = "auto",
    [string]$BindAddress = "127.0.0.1",
    [ValidateRange(1, 65535)]
    [int]$Port = 8080,
    [switch]$SkipConnectivityCheck
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path $PSScriptRoot -Parent
$runtimeDir = Join-Path $projectRoot "dist\netference-win-x64-cuda12"
$exe = Join-Path $runtimeDir "llama-server.exe"

if (-not (Test-Path $exe)) { throw "Runtime was not found. Run scripts\build-windows.ps1 first." }
if (-not (Test-Path $ModelPath -PathType Leaf)) { throw "Model not found: $ModelPath" }

$rpc = $RpcServers -join ","
if (-not $SkipConnectivityCheck) {
    foreach ($endpoint in $RpcServers) {
        if ($endpoint -notmatch "^([^:]+):(\d+)$") { throw "Invalid RPC endpoint: $endpoint" }
        $result = Test-NetConnection -ComputerName $Matches[1] -Port ([int]$Matches[2]) -WarningAction SilentlyContinue
        if (-not $result.TcpTestSucceeded) { throw "RPC worker is unreachable: $endpoint" }
    }
}

Write-Host "Starting coordinator with RPC workers: $rpc"
Write-Host "Context: $ContextSize; KV cache: $CacheTypeK/$CacheTypeV; Flash Attention: $FlashAttention"
$arguments = @(
    "--model", (Resolve-Path $ModelPath).Path,
    "--rpc", $rpc,
    "--n-gpu-layers", "all",
    "--split-mode", "layer",
    "--ctx-size", $ContextSize,
    "--parallel", $Parallel,
    "--cache-type-k", $CacheTypeK,
    "--cache-type-v", $CacheTypeV,
    "--flash-attn", $FlashAttention,
    "--host", $BindAddress,
    "--port", $Port
)
& $exe @arguments
exit $LASTEXITCODE
