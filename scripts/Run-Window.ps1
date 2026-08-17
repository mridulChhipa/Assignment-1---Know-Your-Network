<#
.SYNOPSIS
    COL334 A1 Part B - runs one capture window end to end.

.DESCRIPTION
    Starts dumpcap, then netlab_gen.py, then our own T1/T3 ping series, and
    blocks until the capture finishes. Three things this handles that the
    handout's one-liner does not:

      1. netlab_gen.py never pings T1 (its TARGETS are T2-T5 only), but B1/PL1
         needs RTT to T1 and T3 per window. We run those pings ourselves.
      2. netlab_gen's traceroute phase plus its up-to-19s beacon interval can
         push planted traffic past minute 10, so we capture 660s by default.
         Only captures SHORTER than 10 minutes are penalised.
      3. Filenames are generated, never typed, because a typo scores zero.

.EXAMPLE
    .\Run-Window.ps1 -Roll 2024CS10411 -Day 1 -Window 1
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Roll,
    [Parameter(Mandatory = $true)][ValidateSet(1, 2)][int]$Day,
    [Parameter(Mandatory = $true)][ValidateSet(1, 2, 3)][int]$Window,
    [int]$Duration = 660,
    [int]$Iface,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$Roll = $Roll.Trim().ToUpper()
$root = Get-RepoRoot
$capDir = Ensure-Dir (Join-Path $root 'captures')
$logDir = Ensure-Dir (Join-Path $root 'logs')
$datDir = Ensure-Dir (Join-Path $root 'data\windows')

$stem     = "${Roll}_D${Day}_W${Window}"
$pcapPath = Join-Path $capDir "$stem.pcapng"
$genLog   = Join-Path $logDir "netlab_gen_${Roll}_D${Day}_W${Window}.log"

# --- pre-flight ------------------------------------------------------------

if ((Test-Path $pcapPath) -and -not $Force) {
    throw "$pcapPath already exists. Re-capturing overwrites a window you may need. Pass -Force if that is really what you want."
}

$band = Test-WindowBand -Window $Window
if (-not $band.InBand) {
    $msg = "It is $(Get-Date -Format 'HH:mm') - outside the W$Window band ($($band.Label)). A capture starting outside its band scores ZERO."
    if (-not $Force) { throw $msg }
    Write-Warning $msg
}
elseif ($band.MinutesLeft -lt 2) {
    Write-Warning "Only $($band.MinutesLeft) min left in the W$Window band. The capture must START inside the band - it may run past the end, that is fine."
}

$dumpcap = Get-WiresharkTool -Name 'dumpcap'
$python  = Get-PythonExe
$gen     = Join-Path $root 'netlab_gen.py'
if (-not (Test-Path $gen)) { throw "netlab_gen.py not found at $gen - copy it from the LMS download into the repo root." }

$adapter = Get-ActiveAdapter
if (-not $PSBoundParameters.ContainsKey('Iface')) {
    $Iface = Resolve-DumpcapInterface -Adapter $adapter
}

$gateway = $adapter.Gateway   # T1, re-detected every window because it changes when you move
$t3 = '8.8.8.8'

# Record the address that actually answers as hop 1 - it may differ from the
# configured gateway, and that difference is worth a sentence in the report.
$firstHop = Get-FirstHop
if ($firstHop -and $firstHop -ne $gateway) {
    Write-Warning "Gateway is $gateway but hop 1 answers as $firstHop (likely a virtual/redundant gateway pair). Both are being recorded."
}

# --- snapshot the environment (feeds the report's Appendix tables) ----------

$startTime = Get-Date
$snapshot  = Join-Path $datDir "$stem.txt"

$header = @"
=== COL334 A1 capture window snapshot ===
Roll        : $Roll
Day/Window  : D$Day W$Window   (band $($band.Label))
Start       : $($startTime.ToString('dd-MM-yyyy HH:mm:ss')) IST
Interface   : $($adapter.Alias) [$($adapter.Description)]  dumpcap -i $Iface
Media       : $($adapter.Media)
SSID        : $($adapter.Ssid)
Your IP     : $($adapter.Ip)/$($adapter.Prefix)
Your MAC    : $($adapter.Mac)
Gateway (T1): $gateway
First hop   : $firstHop
DNS         : $($adapter.Dns)
Capture     : $pcapPath  (duration ${Duration}s)
=========================================
"@
$header | Out-File -FilePath $snapshot -Encoding utf8
Write-Host $header -ForegroundColor Cyan

"`n--- ipconfig /all ---"   | Out-File $snapshot -Append -Encoding utf8
ipconfig /all              | Out-File $snapshot -Append -Encoding utf8
"`n--- route print -4 ---"  | Out-File $snapshot -Append -Encoding utf8
route print -4             | Out-File $snapshot -Append -Encoding utf8
"`n--- netsh wlan show interfaces ---" | Out-File $snapshot -Append -Encoding utf8
netsh wlan show interfaces | Out-File $snapshot -Append -Encoding utf8

# --- 1. capture first ------------------------------------------------------

Write-Host "[1/3] starting dumpcap on interface $Iface for ${Duration}s ..." -ForegroundColor Green
$capProc = Start-Process -FilePath $dumpcap `
    -ArgumentList @('-i', "$Iface", '-a', "duration:$Duration", '-w', "`"$pcapPath`"") `
    -PassThru -WindowStyle Minimized

Start-Sleep -Seconds 5
if ($capProc.HasExited) {
    throw "dumpcap exited immediately (code $($capProc.ExitCode)). Run this shell as Administrator and check Npcap is installed."
}

# --- 2. our own T1/T3 pings, for PL1/PL2 -----------------------------------

$pingCount = [Math]::Max(60, $Duration - 60)
Write-Host "[2/3] pinging T1 ($gateway) and T3 ($t3), $pingCount packets each ..." -ForegroundColor Green

$pingT1 = Start-Process -FilePath 'ping' -ArgumentList @('-n', "$pingCount", $gateway) `
    -RedirectStandardOutput (Join-Path $datDir "$stem`_pingT1.txt") -PassThru -WindowStyle Hidden
$pingT3 = Start-Process -FilePath 'ping' -ArgumentList @('-n', "$pingCount", $t3) `
    -RedirectStandardOutput (Join-Path $datDir "$stem`_pingT3.txt") -PassThru -WindowStyle Hidden

# --- 3. the generator ------------------------------------------------------

Write-Host "[3/3] starting netlab_gen.py (takes ~4-8 min) ..." -ForegroundColor Green
$pyArgs = @("`"$gen`"", '--roll', $Roll, '--day', "$Day", '--window', "$Window")
if ($python -like '*\py.exe') { $pyArgs = @('-3') + $pyArgs }

# WorkingDirectory = logs\, because the generator writes its .log to the CWD
# and the submission requires those 12 files named exactly as it names them.
$genProc = Start-Process -FilePath $python -ArgumentList $pyArgs -WorkingDirectory $logDir `
    -RedirectStandardOutput (Join-Path $datDir "$stem`_netlab_stdout.txt") -PassThru -NoNewWindow

Write-Host ""
Write-Host "Capture running. DO NOT close this window or unplug the network." -ForegroundColor Yellow
Write-Host "Finishes at $((Get-Date).AddSeconds($Duration - 5).ToString('HH:mm:ss'))." -ForegroundColor Yellow

while (-not $capProc.HasExited) {
    Start-Sleep -Seconds 15
    $left = [int]($Duration - ((Get-Date) - $startTime).TotalSeconds)
    if ($left -gt 0) { Write-Host ("  {0,4}s remaining ..." -f $left) }
}

foreach ($p in @($genProc, $pingT1, $pingT3)) {
    if ($p -and -not $p.HasExited) { $p | Wait-Process -Timeout 60 -ErrorAction SilentlyContinue }
    if ($p -and -not $p.HasExited) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
}

# --- verify ----------------------------------------------------------------

Write-Host "`nCapture complete. Verifying (never open this file in the Wireshark GUI and save) ..." -ForegroundColor Green
$capinfos = Get-WiresharkTool -Name 'capinfos'
& $capinfos $pcapPath | Tee-Object -FilePath (Join-Path $datDir "$stem`_capinfos.txt")

$tshark = Get-WiresharkTool -Name 'tshark'
$planted = (& $tshark -r $pcapPath -Y 'ip.addr==168.144.154.92' -T fields -e frame.number | Measure-Object).Count
$icmp    = (& $tshark -r $pcapPath -Y "icmp.type==0 && ip.src==$gateway" -T fields -e frame.number | Measure-Object).Count

Write-Host ""
Write-Host "  frames to/from the lab server (168.144.154.92) : $planted" -ForegroundColor $(if ($planted -gt 0) { 'Green' } else { 'Red' })
Write-Host "  ICMP replies from T1 ($gateway)                : $icmp"   -ForegroundColor $(if ($icmp -gt 0) { 'Green' } else { 'Red' })

if ($planted -eq 0) {
    Write-Warning "No lab-server traffic in this capture. Check netlab_gen's stdout in $datDir - if it could not reach the server, post on the forum and re-run this window."
}
if ($icmp -eq 0) {
    Write-Warning "No ICMP replies from the gateway. PL1 needs T1 RTTs; check whether the gateway drops ICMP and note it in the report."
}

$seed = Select-String -Path $genLog -Pattern 'SEED_TAG=(\S+)' -ErrorAction SilentlyContinue
if ($seed) { Write-Host "`n  SEED_TAG: $($seed.Matches[0].Groups[1].Value)  <-- record this in the report" -ForegroundColor Cyan }

Write-Host "`nDone: $pcapPath" -ForegroundColor Green
