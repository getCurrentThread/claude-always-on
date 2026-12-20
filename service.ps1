# Run by the nssm service ClaudeAlwaysOn (see install-nssm.ps1): runs watchdog.ps1 now and every 5 minutes.
# watchdog.ps1 ends with `exit`, so it runs in its own process.
$watchdog = Join-Path $PSScriptRoot 'watchdog.ps1'
while ($true) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $watchdog
    Start-Sleep -Seconds 300
}
