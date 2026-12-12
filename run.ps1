$listener = [System.Net.HttpListener]::IsSupported
if (-not $listener) {
    Write-Error "This system requires Windows HttpListener support."
    exit 1
}

& (Join-Path $PSScriptRoot "server.ps1")
