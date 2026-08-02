[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string]$ModelPath,
    [string[]]$RpcServers = @(),
    [ValidateRange(1, 65536)]
    [int]$PromptTokens = 512,
    [ValidateRange(1, 65536)]
    [int]$GenerateTokens = 128
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path $PSScriptRoot -Parent
$runtimeDir = Join-Path $projectRoot "dist\netference-win-x64-cuda12"
$exe = Join-Path $runtimeDir "llama-bench.exe"

if (-not (Test-Path $exe)) { throw "Runtime was not found. Run scripts\build-windows.ps1 first." }
if (-not (Test-Path $ModelPath -PathType Leaf)) { throw "Model not found: $ModelPath" }

$arguments = @(
    "-m", (Resolve-Path $ModelPath).Path,
    "-ngl", "999",
    "-sm", "layer",
    "-p", $PromptTokens,
    "-n", $GenerateTokens
)
if ($RpcServers.Count -gt 0) {
    $arguments += @("-rpc", ($RpcServers -join ","))
}

& $exe @arguments
exit $LASTEXITCODE
