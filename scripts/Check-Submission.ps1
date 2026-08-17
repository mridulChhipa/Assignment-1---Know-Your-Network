<#
.SYNOPSIS
    Runs the automated structure check on your submission before the graders do.

.DESCRIPTION
    An automated check runs over every submission before a human looks at it,
    and a ZIP that fails costs 10% and one chance to fix it. This reproduces
    every rule stated in the handout:

      * exactly 12 .pcapng and 12 .log, names matching <ROLL>_D<d>_W<w>
      * every capture is pcapng, written by dumpcap, never re-saved
      * every capture is at least 600 s long and STARTS inside its band
      * nothing else in the ZIP

    Pass -Build to stage and zip after the checks pass.

.EXAMPLE
    .\Check-Submission.ps1 -Roll1 2024CS10411 -Roll2 2024CS10499
    .\Check-Submission.ps1 -Roll1 2024CS10411 -Roll2 2024CS10499 -Build
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)][string]$Roll1,
    [Parameter(Mandatory = $true)][string]$Roll2,
    [switch]$Build
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$root = Get-RepoRoot
# Roll numbers sort alphabetically, in capitals, in every filename.
$rolls = @($Roll1.Trim().ToUpper(), $Roll2.Trim().ToUpper()) | Sort-Object
$pair  = "$($rolls[0])_$($rolls[1])"

$errors = @()
$warns  = @()

function Fail { param($m) $script:errors += $m; Write-Host "  [FAIL] $m" -ForegroundColor Red }
function Warn { param($m) $script:warns  += $m; Write-Host "  [WARN] $m" -ForegroundColor Yellow }
function Pass { param($m) Write-Host "  [ OK ] $m" -ForegroundColor Green }

Write-Host "`nCOL334 A1 submission check - team $pair`n" -ForegroundColor Cyan

$bands = @{ 1 = @(8, 11); 2 = @(13, 16); 3 = @(20, 23) }

# --- captures --------------------------------------------------------------

Write-Host "captures/" -ForegroundColor Cyan
$capDir = Join-Path $root 'captures'
$caps = @()
if (-not (Test-Path $capDir)) { Fail "captures/ does not exist" }
else { $caps = @(Get-ChildItem $capDir -File) }

$expected = @()
foreach ($r in $rolls) { foreach ($d in 1, 2) { foreach ($w in 1, 2, 3) { $expected += "${r}_D${d}_W${w}.pcapng" } } }

$pcapngs = @($caps | Where-Object { $_.Extension -eq '.pcapng' })
if ($pcapngs.Count -eq 12) { Pass "12 .pcapng files" }
else { Fail "$($pcapngs.Count) .pcapng files, expected 12" }

foreach ($stray in $caps | Where-Object { $_.Extension -ne '.pcapng' }) {
    Fail "stray file in captures/: $($stray.Name)"
}
foreach ($name in $expected) {
    if (-not ($pcapngs.Name -contains $name)) { Fail "missing capture: $name" }
}
foreach ($f in $pcapngs) {
    if (-not ($expected -contains $f.Name)) { Fail "unexpected capture name: $($f.Name)" }
}

$capinfos = Get-WiresharkTool -Name 'capinfos'
foreach ($f in $pcapngs | Sort-Object Name) {
    $info = & $capinfos $f.FullName 2>&1
    $text = $info -join "`n"

    if ($text -notmatch 'pcapng') { Fail "$($f.Name): not pcapng format" }

    if ($text -match '(?m)^Capture application:\s*(.+)$') {
        $app = $Matches[1].Trim()
        if ($app -match 'Dumpcap|dumpcap') { Pass "$($f.Name): written by $app" }
        else { Fail "$($f.Name): writer is '$app', not dumpcap - was this re-saved from the GUI?" }
    }
    else {
        Fail "$($f.Name): no capture application recorded - this looks converted or re-saved"
    }

    if ($text -match '(?m)^Capture duration:\s*([\d.]+)\s*seconds') {
        $dur = [double]$Matches[1]
        if ($dur -ge 600) { Pass ("$($f.Name): {0:N1} s" -f $dur) }
        else { Fail ("$($f.Name): only {0:N1} s - under 10 minutes scores ZERO for this window" -f $dur) }
    }
    else { Warn "$($f.Name): could not read capture duration" }

    if ($text -match '(?m)^First packet time:\s*(\S+)\s+(\d{2}):(\d{2}):(\d{2})') {
        $date = $Matches[1]; $hour = [int]$Matches[2]; $minute = $Matches[3]
        if ($f.Name -match '_D(\d)_W(\d)\.pcapng$') {
            $w = [int]$Matches[2]
            $b = $bands[$w]
            if ($hour -ge $b[0] -and $hour -lt $b[1]) {
                Pass "$($f.Name): starts $date $hour`:$minute, inside the W$w band"
            }
            else {
                Fail "$($f.Name): starts $hour`:$minute, OUTSIDE the W$w band ($($b[0]):00-$($b[1]):00) - scores ZERO"
            }
        }
    }
    else { Warn "$($f.Name): could not read first packet time" }
}

# Two days must actually be two different dates.
$dates = @{}
foreach ($f in $pcapngs) {
    $text = (& $capinfos $f.FullName 2>&1) -join "`n"
    if ($text -match '(?m)^First packet time:\s*(\d{4}-\d{2}-\d{2})' -and $f.Name -match '_D(\d)_') {
        $d = $Matches[1]
        if (-not $dates.ContainsKey($f.Name)) { $dates[$f.Name] = $d }
    }
}
$d1 = @($dates.GetEnumerator() | Where-Object { $_.Key -match '_D1_' } | ForEach-Object { $_.Value } | Select-Object -Unique)
$d2 = @($dates.GetEnumerator() | Where-Object { $_.Key -match '_D2_' } | ForEach-Object { $_.Value } | Select-Object -Unique)
if ($d1.Count -and $d2.Count) {
    if ($d1[0] -eq $d2[0]) { Fail "D1 and D2 captures are on the same date ($($d1[0])) - the assignment needs two days" }
    else { Pass "two distinct days: D1 $($d1 -join ',')  D2 $($d2 -join ',')" }
}

# --- logs ------------------------------------------------------------------

Write-Host "`nlogs/" -ForegroundColor Cyan
$logDir = Join-Path $root 'logs'
$logs = @()
if (-not (Test-Path $logDir)) { Fail "logs/ does not exist" }
else { $logs = @(Get-ChildItem $logDir -File) }

$expectedLogs = @()
foreach ($r in $rolls) { foreach ($d in 1, 2) { foreach ($w in 1, 2, 3) { $expectedLogs += "netlab_gen_${r}_D${d}_W${w}.log" } } }

$logFiles = @($logs | Where-Object { $_.Extension -eq '.log' })
if ($logFiles.Count -eq 12) { Pass "12 .log files" }
else { Fail "$($logFiles.Count) .log files, expected 12" }
foreach ($name in $expectedLogs) {
    if (-not ($logFiles.Name -contains $name)) { Fail "missing log: $name" }
}
foreach ($f in $logs | Where-Object { $_.Extension -ne '.log' }) { Fail "stray file in logs/: $($f.Name)" }

# SEED_TAG must be identical across a person's six logs.
foreach ($r in $rolls) {
    $tags = @()
    foreach ($f in $logFiles | Where-Object { $_.Name -like "*_${r}_*" }) {
        $m = Select-String -Path $f.FullName -Pattern 'SEED_TAG=(\S+)' | Select-Object -First 1
        if ($m) { $tags += $m.Matches[0].Groups[1].Value }
    }
    $uniq = @($tags | Select-Object -Unique)
    if ($uniq.Count -eq 1) { Pass "$r SEED_TAG = $($uniq[0]) (consistent across all logs)" }
    elseif ($uniq.Count -gt 1) { Fail "$r has inconsistent SEED_TAGs: $($uniq -join ', ') - was a wrong --roll passed?" }
}

# --- report ----------------------------------------------------------------

Write-Host "`nreports" -ForegroundColor Cyan
$partB = Join-Path $root 'report\report.pdf'
$partA = Join-Path $root "report\A1_${pair}_partA.pdf"
if (Test-Path $partB) { Pass "report/report.pdf present (Part B)" } else { Fail "report/report.pdf missing (Part B ZIP needs it)" }
if (Test-Path $partA) { Pass "$(Split-Path -Leaf $partA) present (Part A)" } else { Warn "Part A PDF not built yet: expected report\A1_${pair}_partA.pdf" }

$analysisDir = Join-Path $root 'analysis'
if (Test-Path $analysisDir) { Pass "analysis/ present" } else { Warn "analysis/ missing - the ZIP layout expects it" }

# --- build -----------------------------------------------------------------

Write-Host ""
if ($errors.Count) {
    Write-Host "$($errors.Count) error(s), $($warns.Count) warning(s). Fix the errors before uploading." -ForegroundColor Red
    exit 1
}
Write-Host "All structural checks passed. $($warns.Count) warning(s)." -ForegroundColor Green

if ($Build) {
    $stage = Join-Path $root "submission\A1_${pair}_partB"
    if (Test-Path (Join-Path $root 'submission')) { Remove-Item (Join-Path $root 'submission') -Recurse -Force }
    Ensure-Dir $stage | Out-Null
    Copy-Item $partB (Join-Path $stage 'report.pdf')
    Copy-Item $capDir (Join-Path $stage 'captures') -Recurse
    Copy-Item $logDir (Join-Path $stage 'logs') -Recurse
    Copy-Item $analysisDir (Join-Path $stage 'analysis') -Recurse -Exclude '__pycache__', 'figures', 'out'

    $zip = Join-Path $root "submission\A1_${pair}_partB.zip"
    Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
    Write-Host "`nBuilt $zip" -ForegroundColor Green
    Write-Host "Part A goes up separately as A1_${pair}_partA.pdf" -ForegroundColor Green
    Write-Host "`nZIP contents:" -ForegroundColor Cyan
    Expand-Archive -Path $zip -DestinationPath (Join-Path $root 'submission\_verify') -Force
    Get-ChildItem (Join-Path $root 'submission\_verify') -Recurse |
        ForEach-Object { Write-Host "  $($_.FullName.Substring((Join-Path $root 'submission\_verify').Length + 1))" }
    Remove-Item (Join-Path $root 'submission\_verify') -Recurse -Force
}
else {
    Write-Host "Re-run with -Build to stage and zip." -ForegroundColor Cyan
}
