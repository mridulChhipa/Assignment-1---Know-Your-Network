<#
.SYNOPSIS
    A2.2 - Wi-Fi survey. Run at three different campus locations.

.DESCRIPTION
    netsh reports signal as a percentage, not dBm. Say so in the report; if you
    want dBm, the common approximation is dBm = (pct / 2) - 100, which is a
    vendor heuristic and not a measurement - label it as inferred.

    No monitor mode, no promiscuous capture (rule 6). netsh only lists beacons
    the adapter already hears, which is exactly what is allowed.

.EXAMPLE
    .\Survey-WiFi.ps1 -Location "Bharti Building, 1st floor"
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Location,
    [int]$Repeats = 3
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$root   = Get-RepoRoot
$outDir = Ensure-Dir (Join-Path $root 'data\wifi')
$safe   = ($Location -replace '[^A-Za-z0-9]+', '_').Trim('_')
$stamp  = Get-Date -Format 'yyyyMMdd_HHmm'
$raw    = Join-Path $outDir "${safe}_$stamp.txt"
$csv    = Join-Path $outDir "${safe}_$stamp.csv"

# Force a fresh scan, then read the results a few times - APs come and go
# between scans and the union is a better picture than any single sweep.
"=== Wi-Fi survey ===" | Out-File $raw -Encoding utf8
"Location : $Location" | Out-File $raw -Append -Encoding utf8
"When     : $(Get-Date -Format 'dd-MM-yyyy HH:mm:ss') IST" | Out-File $raw -Append -Encoding utf8
"Adapter  : $((Get-ActiveAdapter).Description)" | Out-File $raw -Append -Encoding utf8

$rows = @{}
for ($r = 1; $r -le $Repeats; $r++) {
    Write-Host "scan $r/$Repeats ..." -ForegroundColor Yellow
    $out = netsh wlan show networks mode=bssid
    "`n--- scan $r at $(Get-Date -Format 'HH:mm:ss') ---" | Out-File $raw -Append -Encoding utf8
    $out | Out-File $raw -Append -Encoding utf8

    $ssid = ''; $auth = ''; $bssid = ''; $signal = ''; $band = ''; $channel = ''
    $radio = ''; $stations = ''; $util = ''; $pending = $null
    foreach ($line in $out) {
        if ($line -match '^SSID\s+\d+\s*:\s*(.*)$')            { $ssid = $Matches[1].Trim(); if (-not $ssid) { $ssid = '<hidden>' } }
        elseif ($line -match '^\s*Authentication\s*:\s*(.+)$') { $auth = $Matches[1].Trim() }
        elseif ($line -match '^\s*BSSID\s+\d+\s*:\s*(\S+)')    { $bssid = $Matches[1].Trim() }
        elseif ($line -match '^\s*Signal\s*:\s*(\d+)%')        { $signal = $Matches[1] }
        elseif ($line -match '^\s*Radio type\s*:\s*(.+)$')     { $radio = $Matches[1].Trim() }
        elseif ($line -match '^\s*Band\s*:\s*(.+)$')           { $band = $Matches[1].Trim() }
        # Bss Load is optional and arrives AFTER the channel, so we fill it into
        # the row we just emitted. Channel utilization is a direct measure of how
        # congested that radio is - good evidence for an A5 finding.
        elseif ($line -match '^\s*Connected Stations\s*:\s*(\d+)') {
            $stations = $Matches[1]
            if ($pending) { $pending.ConnectedStations = $stations }
        }
        elseif ($line -match '^\s*Channel Utilization\s*:\s*(\d+)\s*\((\d+)\s*%\)') {
            $util = $Matches[2]
            if ($pending) { $pending.ChannelUtilPct = $util }
        }
        elseif ($line -match '^\s*Channel\s*:\s*(\d+)\s*$') {
            $channel = $Matches[1]
            if (-not $band) { $band = if ([int]$channel -le 14) { '2.4 GHz' } else { '5 GHz' } }
            if ($bssid) {
                $pending = [pscustomobject]@{
                    Location = $Location
                    SSID     = $ssid
                    BSSID    = $bssid
                    Band     = $band
                    Channel  = [int]$channel
                    SignalPct = $signal
                    SignalDbmApprox = $(if ($signal) { [int]([int]$signal / 2) - 100 } else { '' })
                    RadioType = $radio
                    ConnectedStations = ''
                    ChannelUtilPct = ''
                    Auth     = $auth
                    When     = (Get-Date -Format 'dd-MM-yyyy HH:mm')
                }
                # Keep the strongest sighting of each radio across the repeats.
                if ((-not $rows.ContainsKey($bssid)) -or
                    ([int]$signal -gt [int]$rows[$bssid].SignalPct)) {
                    $rows[$bssid] = $pending
                }
                else { $pending = $rows[$bssid] }
            }
            $band = ''; $channel = ''; $radio = ''
        }
    }
    if ($r -lt $Repeats) { Start-Sleep -Seconds 8 }
}

$all = $rows.Values | Sort-Object SSID, Channel
$all | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

# Summary - the questions A2.2 actually asks
$twoFour = $all | Where-Object { $_.Channel -le 14 }
$overlap = $twoFour | Where-Object { $_.Channel -notin @(1, 6, 11) }

Write-Host "`n=== $Location ===" -ForegroundColor Cyan
Write-Host "  distinct BSSIDs (APs/radios) : $($all.Count)"
Write-Host "  distinct SSIDs               : $(($all.SSID | Select-Object -Unique).Count)"
Write-Host "  2.4 GHz radios               : $($twoFour.Count)"
Write-Host "  2.4 GHz off channels 1/6/11  : $($overlap.Count)  <- the overlap question" -ForegroundColor $(if ($overlap.Count -gt 0) { 'Yellow' } else { 'Green' })
Write-Host "`n  SSIDs seen:" -ForegroundColor Cyan
$all | Group-Object SSID | Sort-Object Count -Descending | ForEach-Object {
    Write-Host ("    {0,-28} {1} radio(s)" -f $_.Name, $_.Count)
}

Write-Host "`nRaw : $raw"
Write-Host "CSV : $csv"
Write-Host "Run this at three different locations, then: python analysis\wifi_summary.py" -ForegroundColor Cyan
