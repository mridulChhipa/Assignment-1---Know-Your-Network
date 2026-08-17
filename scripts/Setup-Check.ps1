<#
.SYNOPSIS
    Verifies the toolchain BEFORE the first capture window. Run this tonight.
    Both teammates must see all-green before 08:00 tomorrow.
#>
[CmdletBinding()]
param([switch]$TestCapture)

. "$PSScriptRoot\_Common.ps1"

$root = Get-RepoRoot
$fail = 0

function Check {
    param([string]$Name, [scriptblock]$Test)
    try {
        $result = & $Test
        Write-Host ("  [ OK ] {0,-22} {1}" -f $Name, $result) -ForegroundColor Green
    }
    catch {
        Write-Host ("  [FAIL] {0,-22} {1}" -f $Name, $_.Exception.Message) -ForegroundColor Red
        $script:fail++
    }
}

Write-Host "`nCOL334 A1 - toolchain check`n" -ForegroundColor Cyan

$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if ($admin) { Write-Host "  [ OK ] Administrator          elevated" -ForegroundColor Green }
else { Write-Host "  [WARN] Administrator          not elevated - dumpcap may fail to open the interface" -ForegroundColor Yellow }

Check 'dumpcap'  { Get-WiresharkTool -Name 'dumpcap' }
Check 'tshark'   { Get-WiresharkTool -Name 'tshark' }
Check 'capinfos' { Get-WiresharkTool -Name 'capinfos' }
Check 'python'   { $p = Get-PythonExe; "$p  ($(& $p --version 2>&1))" }
Check 'netlab_gen.py' {
    $g = Join-Path $root 'netlab_gen.py'
    if (-not (Test-Path $g)) { throw "missing - copy it from Downloads into $root" }
    $g
}

Check 'network' {
    $a = Get-ActiveAdapter
    "$($a.Alias) ip=$($a.Ip) gw=$($a.Gateway) ssid='$($a.Ssid)'"
}
Check 'dumpcap -i N' {
    $a = Get-ActiveAdapter
    "interface $(Resolve-DumpcapInterface -Adapter $a)"
}
Check 'lab server' {
    $r = Test-NetConnection -ComputerName '168.144.154.92' -InformationLevel Quiet -WarningAction SilentlyContinue
    if ($r) { 'reachable (ping)' } else { 'no ICMP reply - not fatal, netlab_gen may still work' }
}

if ($TestCapture) {
    Check '30s test capture' {
        $dumpcap = Get-WiresharkTool -Name 'dumpcap'
        $capinfos = Get-WiresharkTool -Name 'capinfos'
        $a = Get-ActiveAdapter
        $i = Resolve-DumpcapInterface -Adapter $a
        $tmp = Join-Path (Ensure-Dir (Join-Path $root 'data')) 'setup_test.pcapng'
        & $dumpcap -i $i -a duration:30 -w $tmp 2>&1 | Out-Null
        if (-not (Test-Path $tmp)) { throw 'no file written' }
        $info = & $capinfos $tmp
        $fmt = ($info | Select-String 'File type').ToString().Trim()
        $app = ($info | Select-String 'Capture application')
        if ($fmt -notmatch 'pcapng') { throw "wrong format: $fmt" }
        "$fmt / $(if ($app) { $app.ToString().Trim() } else { 'no writer recorded' })"
    }
}

Write-Host ""
if ($fail -eq 0) {
    Write-Host "All checks passed. You are ready to capture." -ForegroundColor Green
    if (-not $TestCapture) { Write-Host "Now run once more with -TestCapture to prove dumpcap can actually write a pcapng." -ForegroundColor Yellow }
}
else {
    Write-Host "$fail check(s) failed - fix these BEFORE 08:00 tomorrow." -ForegroundColor Red
    Write-Host "  winget install --id WiresharkFoundation.Wireshark -e   (accept the Npcap installer)" -ForegroundColor Yellow
    Write-Host "  winget install --id Python.Python.3.12 -e" -ForegroundColor Yellow
}
