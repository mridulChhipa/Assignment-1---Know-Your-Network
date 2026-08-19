<#
.SYNOPSIS
    A3 - the delay experiment. Runs the ping series WHILE capturing ICMP, so
    RTTs can be read at microsecond resolution from the capture.

.DESCRIPTION
    Windows ping rounds RTT to whole milliseconds. Your gateway sits well under
    1 ms and the A3.2 slope over 64->1400 bytes is a fraction of a millisecond
    per link, so the integer output flattens both into nothing. We therefore
    capture ICMP alongside every run and later extract icmp.resptime (computed
    to microseconds by Wireshark). The ping text output is kept as corroborating
    evidence - and the disagreement between the two is itself worth a sentence
    in the report.

    These captures live in data\delay\ and are NOT part of the Part B ZIP.

.EXAMPLE
    .\Measure-Delay.ps1 -Part A31
    .\Measure-Delay.ps1 -Part A32
    .\Measure-Delay.ps1 -Part A33 -Label busy
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][ValidateSet('A31', 'A32', 'A33')][string]$Part,
    [string]$Label = '',
    [int]$Iface
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$root    = Get-RepoRoot
$outDir  = Ensure-Dir (Join-Path $root 'data\delay')
$dumpcap = Get-WiresharkTool -Name 'dumpcap'
$tshark  = Get-WiresharkTool -Name 'tshark'

$adapter = Get-ActiveAdapter
if (-not $PSBoundParameters.ContainsKey('Iface')) { $Iface = Resolve-DumpcapInterface -Adapter $adapter }

$targets = [ordered]@{
    T1 = $adapter.Gateway
    T2 = 'www.iitd.ac.in'
    T3 = '8.8.8.8'
    T4 = 'www.iitb.ac.in'
    T5 = 'www.mit.edu'
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$tag   = if ($Label) { "${Part}_${Label}_$stamp" } else { "${Part}_$stamp" }
$pcap  = Join-Path $outDir "$tag.pcapng"
$txt   = Join-Path $outDir "$tag.txt"

Write-Host "Gateway (T1) for this run: $($adapter.Gateway) on '$($adapter.Ssid)' - record this, it changes when you move." -ForegroundColor Cyan

# Plan the ping runs -------------------------------------------------------

$runs = @()
switch ($Part) {
    'A31' {
        # 50 packets to each of T1-T5, default size.
        foreach ($k in $targets.Keys) {
            $runs += [pscustomobject]@{ Tag = $k; Host = $targets[$k]; Count = 50; Size = 32 }
        }
        $budget = 5 * 50 * 2 + 90   # worst case: every packet hits the 2s timeout
    }
    'A32' {
        # 30 packets at each size, T1 and T3 only. -l is the ICMP payload;
        # the frame is payload + 8 (ICMP hdr) + 20 (IP hdr) + 14 (Ethernet).
        foreach ($k in @('T1', 'T3')) {
            foreach ($size in @(64, 256, 512, 1024, 1400)) {
                $runs += [pscustomobject]@{ Tag = $k; Host = $targets[$k]; Count = 30; Size = $size }
            }
        }
        $budget = 10 * 30 * 2 + 90  # worst case: every packet hits the 2s timeout
    }
    'A33' {
        # 5 minutes continuous to T3. Run once at a busy hour, once at a quiet
        # hour, with -Label busy / -Label quiet.
        if (-not $Label) { throw "A33 needs -Label busy or -Label quiet so the two runs stay distinguishable." }
        $runs += [pscustomobject]@{ Tag = 'T3'; Host = $targets['T3']; Count = 300; Size = 32 }
        $budget = 340
    }
}

Write-Host "Starting ICMP capture (~$budget s) -> $pcap" -ForegroundColor Green
$capProc = Start-Process -FilePath $dumpcap `
    -ArgumentList @('-i', "$Iface", '-f', 'icmp or icmp6', '-a', "duration:$budget", '-w', "`"$pcap`"") `
    -PassThru -WindowStyle Minimized
Start-Sleep -Seconds 3
if ($capProc.HasExited) { throw "dumpcap exited immediately - run this shell as Administrator." }

"# COL334 A1 $Part  $(Get-Date -Format 'dd-MM-yyyy HH:mm:ss') IST" | Out-File $txt -Encoding utf8
"# host=$($adapter.Ip) gw=$($adapter.Gateway) firsthop=$(Get-FirstHop) ssid=$($adapter.Ssid) iface=$($adapter.Alias)" | Out-File $txt -Append -Encoding utf8

foreach ($run in $runs) {
    $line = "`n===== $($run.Tag) $($run.Host)  count=$($run.Count) size=$($run.Size) =====`n"
    Write-Host $line.Trim() -ForegroundColor Yellow
    $line | Out-File $txt -Append -Encoding utf8
    # -4 forces IPv4: www.mit.edu and www.google.com resolve to AAAA here, and
    # the v6 path is both a different route and invisible to an 'icmp' filter.
    # -l payload size, -w 2000 ms timeout so a lost packet does not stall the run
    & ping -4 -n $run.Count -l $run.Size -w 2000 $run.Host 2>&1 | Tee-Object -Variable out | Out-Null
    $out | Out-File $txt -Append -Encoding utf8
    $out | Select-Object -Last 4 | ForEach-Object { Write-Host "  $_" }
}

# The duration budget is a worst-case safety net, not a target. Once the pings
# are finished there is nothing left to record, so drain briefly and stop -
# otherwise a 4-minute measurement costs you 10 minutes of waiting.
Write-Host "`nPings done, draining the capture ..." -ForegroundColor Green
Start-Sleep -Seconds 5
if (-not $capProc.HasExited) {
    Stop-Process -Id $capProc.Id -ErrorAction SilentlyContinue
    $capProc | Wait-Process -Timeout 20 -ErrorAction SilentlyContinue
}

# Extract true RTTs --------------------------------------------------------

$csv = Join-Path $outDir "$tag.csv"
Write-Host "Extracting icmp.resptime -> $csv" -ForegroundColor Green
'frame,time_epoch,src,dst,ttl,frame_len,icmp_data_len,resptime_ms' | Out-File $csv -Encoding utf8
# separator=, must be quoted: PowerShell reads a bare comma as the array operator
& $tshark -r $pcap -Y 'icmp.type==0' -T fields -E 'separator=,' `
    -e frame.number -e frame.time_epoch -e ip.src -e ip.dst -e ip.ttl `
    -e frame.len -e data.len -e icmp.resptime | Out-File $csv -Append -Encoding utf8

$n = (Get-Content $csv | Measure-Object -Line).Lines - 1
Write-Host "`n$n echo replies extracted." -ForegroundColor Green
Write-Host "Raw ping text : $txt"
Write-Host "Capture       : $pcap"
Write-Host "Next          : python analysis\delay_plots.py --part $Part" -ForegroundColor Cyan
