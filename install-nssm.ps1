# Installs service.ps1 as the nssm service ClaudeAlwaysOn, running as the current user (claude needs this
# user's ~/.claude login), auto start. Asks for this user's Windows password once. -Uninstall removes it.
# Every step is written to install-nssm.log, because the elevated window's output does not come back.
param(
    [switch]$Uninstall,
    [string]$Service = 'ClaudeAlwaysOn'
)
$log = Join-Path $PSScriptRoot 'install-nssm.log'

$me = [Security.Principal.WindowsIdentity]::GetCurrent()
if (-not ([Security.Principal.WindowsPrincipal]$me).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $argv = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"", '-Service', $Service)
    if ($Uninstall) { $argv += '-Uninstall' }
    $p = Start-Process powershell.exe -Verb RunAs -Wait -PassThru -ArgumentList $argv
    exit $p.ExitCode
}

Start-Transcript -Path $log -Force | Out-Null
$nssm = (Get-Command nssm -ErrorAction Stop).Source

if ($Uninstall) {
    & $nssm stop $Service
    & $nssm remove $Service confirm
    Stop-Transcript | Out-Null
    return
}

$cred = Get-Credential -UserName "$env:COMPUTERNAME\$env:USERNAME" -Message "Windows password of $env:USERNAME, for the ClaudeAlwaysOn service logon"
if (-not $cred) { "cancelled"; Stop-Transcript | Out-Null; exit 1 }

$script = Join-Path $PSScriptRoot 'service.ps1'
$svcLog = Join-Path $PSScriptRoot 'service.log'
if (Get-Service $Service -ErrorAction SilentlyContinue) { & $nssm stop $Service; & $nssm remove $Service confirm }
& $nssm install $Service powershell.exe "-NoProfile -ExecutionPolicy Bypass -File `"$script`""
& $nssm set $Service AppDirectory $PSScriptRoot
& $nssm set $Service DisplayName 'Claude Always-On'
& $nssm set $Service Description 'Keeps one background Claude Code session alive (watchdog.ps1 every 5 min).'
& $nssm set $Service Start SERVICE_AUTO_START
& $nssm set $Service AppStdout $svcLog
& $nssm set $Service AppStderr $svcLog
& $nssm set $Service AppRotateFiles 1
& $nssm set $Service AppRotateBytes 1048576
& $nssm set $Service AppExit Default Restart
& $nssm set $Service AppRestartDelay 10000
& $nssm set $Service AppKillProcessTree 0   # stopping the service leaves the claude daemon and session running
& $nssm set $Service ObjectName $cred.UserName $cred.GetNetworkCredential().Password
& $nssm start $Service
"EXIT=$LASTEXITCODE"
& $nssm status $Service
Stop-Transcript | Out-Null
