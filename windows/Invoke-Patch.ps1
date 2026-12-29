#Requires -RunAsAdministrator
param([switch]$Scheduled)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\Common.ps1"

$cfg = Read-Config
if ($Scheduled -and $cfg.SCHEDULE -eq 'monthly-first' -and (Get-Date).Day -gt 7) { return }

$logDir = Join-Path $PSScriptRoot 'logs'
New-Item -ItemType Directory -Path $logDir -Force | Out-Null
$log = Join-Path $logDir ('patch-{0:yyyyMMdd-HHmm}.log' -f (Get-Date))

$status = 'success'
$installed = 0
$rebootRequired = $false
$errorText = ''

try {
    Import-Module PSWindowsUpdate
    # No -MicrosoftUpdate: product updates such as SQL Server CUs stay out of scope
    $params = @{ AcceptAll = $true; IgnoreReboot = $true; NotCategory = 'Drivers', 'Feature Packs', 'Upgrades' }
    if ($cfg.UPDATE_TYPE -eq 'security') { $params.Category = 'Security Updates', 'Critical Updates' }

    $result = Install-WindowsUpdate @params -Verbose *>&1 | Tee-Object -FilePath $log
    $installed = @($result | Where-Object { $_.Result -eq 'Installed' }).Count
    $failed = @($result | Where-Object { $_.Result -eq 'Failed' })
    if ($failed) {
        $status = 'failed'
        $errorText = 'Failed: ' + (($failed | ForEach-Object { $_.KB }) -join ', ')
    }
    $rebootRequired = [bool](Get-WURebootStatus -Silent)
} catch {
    $status = 'failed'
    $errorText = $_.Exception.Message
    $_ | Out-String | Out-File $log -Append
}

Send-Webhook $cfg -Status $status -Installed $installed -RebootRequired $rebootRequired -ErrorText $errorText

if ($rebootRequired -and $cfg.AUTO_REBOOT -eq 'true') {
    'Reboot required, restarting' | Out-File $log -Append
    Restart-Computer -Force
}
