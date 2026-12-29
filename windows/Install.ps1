#Requires -RunAsAdministrator
param([switch]$Uninstall)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Common.ps1"

$taskName = 'VmSchedulingPatch'
$au = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate\AU'

if ($Uninstall) {
    Unregister-ScheduledTask -TaskName $taskName -Confirm:$false -ErrorAction SilentlyContinue
    Remove-ItemProperty -Path $au -Name NoAutoUpdate -ErrorAction SilentlyContinue
    'Uninstalled: scheduled task removed, built-in automatic updates restored'
    return
}

$cfg = Read-Config

[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
if (-not (Get-Module -ListAvailable PSWindowsUpdate)) {
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null
    Install-Module PSWindowsUpdate -Scope AllUsers -Force
}

$day = @{ SAT = 'Saturday'; SUN = 'Sunday' }[$cfg.SCHEDULE_DAY]
$action = New-ScheduledTaskAction -Execute 'powershell.exe' `
    -Argument "-NoProfile -ExecutionPolicy Bypass -File `"$PSScriptRoot\Invoke-Patch.ps1`" -Scheduled"
# Always weekly: Invoke-Patch.ps1 -Scheduled skips days after the 7th when SCHEDULE=monthly-first
$trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek $day -At $cfg.SCHEDULE_TIME
# -At stores a UTC-anchored boundary; rewrite it as local time so day and hour follow the host clock
$trigger.StartBoundary = ([datetime]$cfg.SCHEDULE_TIME).ToString('s')
$principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Force | Out-Null

# Disable built-in automatic updates last, only after the replacement task exists
# New-Item -Force on an existing registry key would wipe its values
if (-not (Test-Path $au)) { New-Item -Path $au -Force | Out-Null }
Set-ItemProperty -Path $au -Name NoAutoUpdate -Value 1 -Type DWord

Send-Webhook $cfg -Status 'test'
"Installed: task '$taskName' runs $($cfg.SCHEDULE) on $day at $($cfg.SCHEDULE_TIME), update type '$($cfg.UPDATE_TYPE)'"
