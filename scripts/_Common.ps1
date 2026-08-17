# Shared helpers for the COL334 A1 scripts. Dot-source this:  . "$PSScriptRoot\_Common.ps1"

$script:WsDirs = @(
    "C:\Program Files\Wireshark",
    "C:\Program Files (x86)\Wireshark"
)

function Get-RepoRoot {
    return (Split-Path -Parent $PSScriptRoot)
}

function Get-WiresharkTool {
    param([Parameter(Mandatory = $true)][string]$Name)

    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }

    foreach ($dir in $script:WsDirs) {
        $p = Join-Path $dir "$Name.exe"
        if (Test-Path $p) { return $p }
    }
    throw "$Name not found. Install Wireshark (winget install --id WiresharkFoundation.Wireshark -e) and re-run."
}

function Get-PythonExe {
    foreach ($candidate in @('py', 'python3', 'python')) {
        $cmd = Get-Command $candidate -ErrorAction SilentlyContinue
        if (-not $cmd) { continue }
        # The Microsoft Store stub lives under WindowsApps and cannot run scripts.
        if ($cmd.Source -like '*\WindowsApps\*') { continue }
        return $cmd.Source
    }

    # PATH is only refreshed in a NEW shell, so a Python installed minutes ago is
    # invisible to the shell you installed it from. Probe the usual locations
    # directly rather than making you reopen the terminal at 08:00.
    $roots = @(
        "$env:LOCALAPPDATA\Programs\Python",
        "$env:ProgramFiles\Python312", "$env:ProgramFiles\Python311", "$env:ProgramFiles\Python313",
        "C:\Python312", "C:\Python311"
    )
    foreach ($root in $roots) {
        if (-not (Test-Path $root)) { continue }
        $hit = Get-ChildItem -Path $root -Filter 'python.exe' -Recurse -Depth 2 -ErrorAction SilentlyContinue |
               Sort-Object FullName -Descending | Select-Object -First 1
        if ($hit) { return $hit.FullName }
    }

    throw "No real Python found (the WindowsApps stub does not count). Install with: winget install --id Python.Python.3.12 -e"
}

function Get-ActiveAdapter {
    # The adapter carrying the default route - the one we capture on.
    $route = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
             Sort-Object RouteMetric, ifMetric | Select-Object -First 1
    if (-not $route) { throw "No default route found - are you connected to the network?" }

    $adapter = Get-NetAdapter -InterfaceIndex $route.InterfaceIndex
    $ip = Get-NetIPAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue |
          Select-Object -First 1
    $dns = (Get-DnsClientServerAddress -InterfaceIndex $route.InterfaceIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue).ServerAddresses

    $ssid = ''
    if ($adapter.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11') {
        $wlan = netsh wlan show interfaces
        $m = $wlan | Select-String '^\s*SSID\s*:\s*(.+)$'
        if ($m) { $ssid = $m[0].Matches[0].Groups[1].Value.Trim() }
    }

    return [pscustomobject]@{
        Index       = $route.InterfaceIndex
        Alias       = $adapter.Name
        Description = $adapter.InterfaceDescription
        Guid        = $adapter.InterfaceGuid
        Mac         = $adapter.MacAddress
        Ip          = $(if ($ip) { $ip.IPAddress } else { '' })
        Prefix      = $(if ($ip) { $ip.PrefixLength } else { '' })
        Gateway     = $route.NextHop
        Dns         = ($dns -join ', ')
        Ssid        = $ssid
        Media       = $(if ($adapter.InterfaceDescription -match 'Wi-?Fi|Wireless|802\.11') { 'Wi-Fi' } else { 'Ethernet' })
    }
}

function Get-FirstHop {
    <#
      The address in your routing table is not necessarily the address that
      answers as hop 1. On this campus the default gateway is 10.184.0.1 but the
      TTL-exceeded messages come from 10.184.0.13 - the signature of a redundant
      router pair (HSRP/VRRP) where .1 is a virtual IP shared between two
      physical routers and .13 is the active one's own interface.

      The handout flags this explicitly: "your gateway should be hop 1 ... If it
      isn't, something interesting is going on and it's worth a sentence in your
      report." So we record both, every time.
    #>
    param([string]$Probe = '8.8.8.8')

    $out = tracert -d -4 -h 1 -w 400 $Probe 2>&1
    foreach ($line in $out) {
        if ($line -match '^\s*1\s+.*?((?:\d{1,3}\.){3}\d{1,3})\s*$') { return $Matches[1] }
    }
    return ''
}

function Resolve-DumpcapInterface {
    # Map the active adapter's GUID onto the number dumpcap -D reports.
    param([Parameter(Mandatory = $true)]$Adapter)

    $dumpcap = Get-WiresharkTool -Name 'dumpcap'
    $listing = & $dumpcap -D
    foreach ($line in $listing) {
        if ($line -match "^\s*(\d+)\..*$([regex]::Escape($Adapter.Guid))") {
            return [int]$Matches[1]
        }
    }
    Write-Warning "Could not match adapter GUID $($Adapter.Guid) in 'dumpcap -D'. Listing:"
    $listing | ForEach-Object { Write-Warning "  $_" }
    throw "Pass the interface number explicitly with -Iface <n>."
}

# Capture window bands, per the handout.
$script:Bands = @{
    1 = @{ Start = 8;  End = 11; Label = '08:00-11:00' }
    2 = @{ Start = 13; End = 16; Label = '13:00-16:00' }
    3 = @{ Start = 20; End = 23; Label = '20:00-23:00' }
}

function Test-WindowBand {
    param(
        [Parameter(Mandatory = $true)][int]$Window,
        [datetime]$Now = (Get-Date)
    )
    $band = $script:Bands[$Window]
    $hour = $Now.Hour
    return [pscustomobject]@{
        InBand = ($hour -ge $band.Start -and $hour -lt $band.End)
        Label  = $band.Label
        # Minutes left before the band closes; a capture must START inside it.
        MinutesLeft = [int](([datetime]::new($Now.Year, $Now.Month, $Now.Day, $band.End, 0, 0) - $Now).TotalMinutes)
    }
}

function Ensure-Dir {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path -Force | Out-Null }
    return $Path
}
