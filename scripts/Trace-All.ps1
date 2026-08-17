<#
.SYNOPSIS
    A2.1 - the router hunt. Traceroutes a list of campus and off-campus hosts
    and saves the raw output, one file per host.

.DESCRIPTION
    Note on the rules of engagement: the handout's appendix suggests
    `nmap -sn -T2 10.24.16.0/24`, but rule 5 forbids scanning student or staff
    devices and a /24 sweep on an access subnet will hit laptops. This script
    only traces to named, published services. Do not add subnet sweeps.

    A name that does not resolve is still a result - it is kept in the output.

.EXAMPLE
    .\Trace-All.ps1 -Location "Hostel - Kailash"
#>
[CmdletBinding()]
param(
    [string]$Location = '',
    [string[]]$ExtraHosts = @(),
    [int]$MaxHops = 20
)

$ErrorActionPreference = 'Stop'
. "$PSScriptRoot\_Common.ps1"

$root  = Get-RepoRoot
$stamp = Get-Date -Format 'yyyyMMdd_HHmm'
$outDir = Ensure-Dir (Join-Path $root "data\traces\$stamp")

$adapter = Get-ActiveAdapter

# Campus services. Add every department site you can find - more distinct
# destinations means more distinct internal hops, which is where the marks are.
$campus = @(
    'www.iitd.ac.in', 'moodle.iitd.ac.in', 'library.iitd.ac.in', 'webmail.iitd.ac.in',
    'cse.iitd.ac.in', 'ee.iitd.ac.in', 'maths.iitd.ac.in', 'physics.iitd.ac.in',
    'chemistry.iitd.ac.in', 'me.iitd.ac.in', 'civil.iitd.ac.in', 'textile.iitd.ac.in',
    'cc.iitd.ac.in', 'hostel.iitd.ac.in', 'placement.iitd.ac.in', 'sac.iitd.ac.in',
    'bsw.iitd.ac.in', 'ird.iitd.ac.in'
)
$offCampus = @('www.iitb.ac.in', 'www.mit.edu', '8.8.8.8', '1.1.1.1', 'www.google.com')
$hosts = @($adapter.Gateway) + $campus + $offCampus + $ExtraHosts | Select-Object -Unique

$meta = Join-Path $outDir '_run.txt'
@"
=== A2.1 traceroute run ===
When     : $(Get-Date -Format 'dd-MM-yyyy HH:mm:ss') IST
Where    : $Location
Interface: $($adapter.Alias) ($($adapter.Media))  SSID '$($adapter.Ssid)'
Your IP  : $($adapter.Ip)/$($adapter.Prefix)
Gateway  : $($adapter.Gateway)   (routing table)
First hop: $(Get-FirstHop)   (answers the TTL-exceeded - may differ from the gateway)
DNS      : $($adapter.Dns)
Hosts    : $($hosts.Count)
"@ | Out-File $meta -Encoding utf8

Write-Host "Tracing $($hosts.Count) hosts from '$Location' -> $outDir" -ForegroundColor Cyan

$i = 0
foreach ($h in $hosts) {
    $i++
    $safe = ($h -replace '[^A-Za-z0-9._-]', '_')
    $file = Join-Path $outDir "$safe.txt"
    Write-Host ("[{0,2}/{1}] tracert {2}" -f $i, $hosts.Count, $h) -ForegroundColor Yellow

    "# host: $h" | Out-File $file -Encoding utf8
    "# when: $(Get-Date -Format 'dd-MM-yyyy HH:mm:ss')" | Out-File $file -Append -Encoding utf8
    "# from: $Location  gw=$($adapter.Gateway)" | Out-File $file -Append -Encoding utf8

    $resolved = ''
    try { $resolved = ([System.Net.Dns]::GetHostAddresses($h) | Select-Object -First 1).IPAddressToString }
    catch { $resolved = 'DNS RESOLUTION FAILED' }
    "# resolved: $resolved" | Out-File $file -Append -Encoding utf8
    "" | Out-File $file -Append -Encoding utf8

    if ($resolved -eq 'DNS RESOLUTION FAILED') {
        Write-Host "         does not resolve - recorded as a result, moving on" -ForegroundColor DarkGray
        "tracert not run: name does not resolve" | Out-File $file -Append -Encoding utf8
        continue
    }

    # -d no reverse DNS, -h hop limit, -w 300 ms per probe
    & tracert -d -h $MaxHops -w 300 $h 2>&1 | Out-File $file -Append -Encoding utf8
}

Write-Host "`nDone. Next:" -ForegroundColor Green
Write-Host "  python analysis\parse_traces.py --dir data\traces\$stamp" -ForegroundColor Cyan
