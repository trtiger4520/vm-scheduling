# Keep the .ps1 files ASCII-only: Windows PowerShell 5.1 reads BOM-less scripts as ANSI

function Read-Config {
    $path = Join-Path $PSScriptRoot '.env'
    if (-not (Test-Path $path)) { throw ".env not found: $path" }

    $cfg = @{}
    foreach ($line in Get-Content $path -Encoding UTF8) {
        if ($line -match '^\s*([A-Z_]+)\s*=\s*(.*?)\s*$') { $cfg[$Matches[1]] = $Matches[2] }
    }

    $allowed = @{
        UPDATE_TYPE  = 'security', 'all'
        SCHEDULE     = 'monthly-first', 'weekly'
        SCHEDULE_DAY = 'SAT', 'SUN'
        AUTO_REBOOT  = 'true', 'false'
    }
    foreach ($key in $allowed.Keys) {
        if ($cfg[$key] -notin $allowed[$key]) {
            throw "$key must be one of: $($allowed[$key] -join ', ') (got '$($cfg[$key])')"
        }
    }
    if ($cfg.SCHEDULE_TIME -notmatch '^([01]\d|2[0-3]):[0-5]\d$') {
        throw "SCHEDULE_TIME must be HH:MM (got '$($cfg.SCHEDULE_TIME)')"
    }
    $cfg
}

function Send-Webhook($cfg, [string]$Status, [int]$Installed = 0, [bool]$RebootRequired = $false, [string]$ErrorText = '') {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    $payload = [ordered]@{
        host            = $env:COMPUTERNAME
        os              = 'windows'
        status          = $Status
        update_type     = $cfg.UPDATE_TYPE
        installed       = $Installed
        reboot_required = $RebootRequired
        error           = $ErrorText
        time            = (Get-Date).ToString('o')
    }
    $text = "[$Status] $($env:COMPUTERNAME) windows: installed=$Installed reboot_required=$("$RebootRequired".ToLower())"
    # Discord rejects content longer than 2000 characters
    if ($ErrorText) { $text += "`n" + $ErrorText.Substring(0, [Math]::Min(1500, $ErrorText.Length)) }

    $targets = @(
        @{ Url = $cfg.DISCORD_WEBHOOK_URL; Body = @{ content = $text } }
        @{ Url = $cfg.ACTIVEPIECES_WEBHOOK_URL; Body = $payload }
    )
    foreach ($target in $targets) {
        if (-not $target.Url) { continue }
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes(($target.Body | ConvertTo-Json -Compress))
            Invoke-RestMethod -Uri $target.Url -Method Post -ContentType 'application/json; charset=utf-8' -Body $bytes -TimeoutSec 30 | Out-Null
        } catch {
            Write-Warning "Webhook failed: $($_.Exception.Message)"
        }
    }
}
