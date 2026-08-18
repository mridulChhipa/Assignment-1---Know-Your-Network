<#
.SYNOPSIS
    A2.1 - measures RTT to every router hop you discovered.

.DESCRIPTION
    The hop table asks for "round-trip time to it". The times printed by tracert
    are ICMP TTL-exceeded responses, which routers generate on their slow path
    at low priority - they are systematically noisier and often higher than the
    router's real RTT. Pinging each hop directly gives a cleaner number, and the
    difference between the two is itself worth a sentence.

    Hops that do not answer a direct ping are recorded as such: plenty of
    routers rate-limit or drop ICMP echo while still sending TTL-exceeded, and
    "responds to traceroute but not to ping" is a real observation about that
    device, not a failure of yours.

.EXAMPLE
    .\Ping-Hops.ps1 -Location "Music Room"
#>
[CmdletBinding()]
param(
    [string]$Location = '',
    [int]$Count = 10,
    [string]$HopTable = 'analysis\out\hop_table.csv'
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$root = Get-RepoRoot
$path = if ([System.IO.Path]::IsPathRooted($HopTable)) { $HopTable } else { Join-Path $root $HopTable }
if (-not (Test-Path $path)) {
    throw "No hop table at $path - run Trace-All.ps1 then parse_traces.py first."
}

$outDir = Ensure-Dir (Join-Path $root 'data\hops')
$stamp  = Get-Date -Format 'yyyyMMdd_HHmm'
$safe   = if ($Location) { ($Location -replace '[^A-Za-z0-9]+', '_').Trim('_') } else { 'run' }
$raw    = Join-Path $outDir "${safe}_$stamp.txt"
$csv    = Join-Path $outDir "${safe}_$stamp.csv"

$adapter = Get-ActiveAdapter
@"
=== A2.1 hop RTT measurement ===
When     : $(Get-Date -Format 'dd-MM-yyyy HH:mm:ss') IST
Where    : $Location
Your IP  : $($adapter.Ip)   SSID '$($adapter.Ssid)'
Gateway  : $($adapter.Gateway)   first hop $(Get-FirstHop)
"@ | Out-File $raw -Encoding utf8

$hops = Import-Csv $path
Write-Host "Pinging $($hops.Count) hops, $Count packets each, from '$Location'" -ForegroundColor Cyan

$results = @()
foreach ($h in $hops) {
    $ip = $h.hop_ip
    Write-Host ("  {0,-16} " -f $ip) -NoNewline

    "`n===== $ip =====" | Out-File $raw -Append -Encoding utf8
    $out = & ping -n $Count -w 1500 $ip 2>&1
    $out | Out-File $raw -Append -Encoding utf8

    $min = ''; $max = ''; $avg = ''; $loss = ''
    # Windows ping localises these strings; match the numbers, not the words.
    if (($out -join ' ') -match 'Minimum = (\d+)ms, Maximum = (\d+)ms, Average = (\d+)ms') {
        $min = $Matches[1]; $max = $Matches[2]; $avg = $Matches[3]
    }
    if (($out -join ' ') -match '\((\d+)%\s*loss\)') { $loss = $Matches[1] }

    if ($min -ne '') {
        Write-Host ("min {0,3} ms  avg {1,3} ms  loss {2,3}%" -f $min, $avg, $loss) -ForegroundColor Green
        $state = 'responds to ping'
    }
    elseif ($loss -eq '100') {
        Write-Host "no echo reply (but it answered traceroute)" -ForegroundColor Yellow
        $state = 'TTL-exceeded only - drops or rate-limits echo'
    }
    else {
        Write-Host "unreachable" -ForegroundColor DarkGray
        $state = 'unreachable'
    }

    $results += [pscustomobject]@{
        Location      = $Location
        HopIp         = $ip
        NTraces       = $h.n_traces
        Positions     = $h.positions
        PingMinMs     = $min
        PingAvgMs     = $avg
        PingMaxMs     = $max
        LossPct       = $loss
        TracertMinMs  = $h.rtt_min_ms
        State         = $state
        RoleGuess     = $h.role_guess
        When          = (Get-Date -Format 'dd-MM-yyyy HH:mm')
    }
}

$results | Export-Csv -Path $csv -NoTypeInformation -Encoding UTF8

$answered = @($results | Where-Object { $_.PingMinMs -ne '' })
$silent   = @($results | Where-Object { $_.State -like 'TTL-exceeded only*' })

Write-Host "`n$($answered.Count)/$($results.Count) hops answered a direct ping." -ForegroundColor Cyan
if ($silent.Count) {
    Write-Host "$($silent.Count) answered traceroute but not ping - name them in the report:" -ForegroundColor Yellow
    $silent | ForEach-Object { Write-Host "  $($_.HopIp)" }
}

# RTT clusters separate 'in this building' from 'across the Delhi fibre run'.
if ($answered.Count) {
    Write-Host "`nRTT clusters (this is what tells you where a hop physically sits):" -ForegroundColor Cyan
    $answered | Sort-Object { [int]$_.PingMinMs } | ForEach-Object {
        $bar = '#' * [Math]::Min(40, [int]$_.PingMinMs)
        Write-Host ("  {0,-16} {1,4} ms  {2}" -f $_.HopIp, $_.PingMinMs, $bar)
    }
}

Write-Host "`nRaw : $raw"
Write-Host "CSV : $csv   <- the RTT column of your A2.1 hop table" -ForegroundColor Green
