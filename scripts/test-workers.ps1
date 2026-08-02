[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string[]]$RpcServers
)

$ErrorActionPreference = "Stop"
$failed = $false

foreach ($endpoint in $RpcServers) {
    if ($endpoint -notmatch "^([^:]+):(\d+)$") {
        Write-Error "Invalid RPC endpoint: $endpoint"
        $failed = $true
        continue
    }

    $hostName = $Matches[1]
    $port = [int]$Matches[2]
    $result = Test-NetConnection -ComputerName $hostName -Port $port -WarningAction SilentlyContinue
    [pscustomobject]@{
        Endpoint = $endpoint
        Reachable = $result.TcpTestSucceeded
        RemoteAddress = $result.RemoteAddress
        Interface = $result.InterfaceAlias
    }
    if (-not $result.TcpTestSucceeded) { $failed = $true }
}

if ($failed) { exit 1 }
