#Requires -RunAsAdministrator
<#
.SYNOPSIS
  PureShield for Windows — One-click adult content blocker.
  Configures Cloudflare for Families DNS, live StevenBlack hosts blocklist + SafeSearch,
  disables browser DoH bypass (Chrome, Edge, Brave, Firefox), and installs a 5-min watchdog task.
#>

param(
    [ValidateSet("Cloudflare", "CleanBrowsing")]
    [string]$Provider = "Cloudflare"
)

$ErrorActionPreference = "Stop"
$BeginMarker = "# BEGIN PURESHIELD MANAGED BLOCK"
$EndMarker   = "# END PURESHIELD MANAGED BLOCK"
$SupportDir  = Join-Path $env:ProgramData "PureShield"
$HostsPath   = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
$BlockFile   = Join-Path $SupportDir "hosts.block"
$WatchdogPs1 = Join-Path $SupportDir "watchdog.ps1"
$ListUrl     = "https://raw.githubusercontent.com/StevenBlack/hosts/master/alternates/porn/hosts"

$DnsIPv4 = if ($Provider -eq "Cloudflare") { @("1.1.1.3", "1.0.0.3") } else { @("185.228.168.168", "185.228.169.168") }
$DnsIPv6 = if ($Provider -eq "Cloudflare") { @("2606:4700:4700::1113", "2606:4700:4700::1003") } else { @("2a0d:2a00:1::", "2a0d:2a00:2::") }

Write-Host "[1/5] Preparing $SupportDir ..." -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path $SupportDir | Out-Null

Write-Host "[2/5] Setting system DNS to $Provider ($($DnsIPv4 -join ', ')) ..." -ForegroundColor Cyan
Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | ForEach-Object {
    try {
        Set-DnsClientServerAddress -InterfaceIndex $_.InterfaceIndex -ServerAddresses ($DnsIPv4 + $DnsIPv6)
        Write-Host "  Locked DNS on $($_.Name)" -ForegroundColor Green
    } catch {
        Write-Warning "  Skipped $($_.Name): $_"
    }
}

Write-Host "[3/5] Downloading live blocklist & applying SafeSearch to hosts ..." -ForegroundColor Cyan
$raw = (Invoke-WebRequest -Uri $ListUrl -UseBasicParsing -TimeoutSec 30).Content
$domains = [System.Collections.Generic.HashSet[string]]::new()
foreach ($line in ($raw -split "`r?`n")) {
    $t = $line.Trim().ToLower()
    if ([string]::IsNullOrWhiteSpace($t) -or $t.StartsWith("#")) { continue }
    $parts = $t -split "\s+"
    if ($parts.Length -ge 2 -and ($parts[0] -eq "0.0.0.0" -or $parts[0] -eq "127.0.0.1")) {
        $d = $parts[1]
        if ($d -notin @("localhost", "broadcasthost", "local") -and $d.Contains(".")) {
            [void]$domains.Add($d)
        }
    }
}

$sb = [System.Text.StringBuilder]::new()
[void]$sb.AppendLine($BeginMarker)
[void]$sb.AppendLine("# Force SafeSearch & YouTube Strict Restricted Mode")
[void]$sb.AppendLine("216.239.38.120 www.google.com google.com www.google.co.in google.co.in forcesafesearch.google.com")
[void]$sb.AppendLine("216.239.38.120 www.youtube.com m.youtube.com youtubei.googleapis.com www.youtube-nocookie.com restrict.youtube.com")
[void]$sb.AppendLine("204.79.197.220 www.bing.com bing.com strict.bing.com")
[void]$sb.AppendLine("52.142.124.215 duckduckgo.com www.duckduckgo.com safe.duckduckgo.com")
[void]$sb.AppendLine("# Blocked domains ($($domains.Count))")
foreach ($d in ($domains | Sort-Object)) {
    [void]$sb.AppendLine("0.0.0.0 $d")
}
[void]$sb.AppendLine($EndMarker)
$sb.ToString() | Set-Content -Path $BlockFile -Encoding UTF8

# Strip previous managed block and append new block
if (Test-Path $HostsPath) {
    attrib -R $HostsPath | Out-Null
    $existing = Get-Content -Path $HostsPath -Raw -ErrorAction SilentlyContinue
} else {
    $existing = ""
}
$pattern = "(?s)\r?\n?$([regex]::Escape($BeginMarker)).*?$([regex]::Escape($EndMarker))\r?\n?"
$cleaned = ([regex]::Replace($existing, $pattern, "`r`n")).TrimEnd() + "`r`n`r`n"
($cleaned + $sb.ToString()) | Set-Content -Path $HostsPath -Encoding UTF8
attrib +R $HostsPath | Out-Null
Write-Host "  Applied $($domains.Count) blocked domains + SafeSearch." -ForegroundColor Green

Write-Host "[4/5] Locking browser Secure DNS (DoH Off) via Registry ..." -ForegroundColor Cyan
$chromePolicies = @(
    "HKLM:\SOFTWARE\Policies\Google\Chrome",
    "HKLM:\SOFTWARE\Policies\Microsoft\Edge",
    "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"
)
foreach ($key in $chromePolicies) {
    New-Item -Path $key -Force | Out-Null
    Set-ItemProperty -Path $key -Name "DnsOverHttpsMode" -Value "off" -Type String
    Set-ItemProperty -Path $key -Name "ForceGoogleSafeSearch" -Value 1 -Type DWord
    Set-ItemProperty -Path $key -Name "ForceYouTubeRestrict" -Value 2 -Type DWord
}
$ffKey = "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS"
New-Item -Path $ffKey -Force | Out-Null
Set-ItemProperty -Path $ffKey -Name "Enabled" -Value 0 -Type DWord
Set-ItemProperty -Path $ffKey -Name "Locked" -Value 1 -Type DWord

Write-Host "[5/5] Installing 5-minute self-healing watchdog task ..." -ForegroundColor Cyan
$wdCode = @"
`$ErrorActionPreference = 'SilentlyContinue'
`$dns = @('$($DnsIPv4[0])', '$($DnsIPv4[1])')
Get-NetAdapter | Where-Object { `$_.Status -eq 'Up' } | ForEach-Object {
    `$cur = (Get-DnsClientServerAddress -InterfaceIndex `$_.InterfaceIndex -AddressFamily IPv4).ServerAddresses
    if (`$cur -notcontains '$($DnsIPv4[0])') {
        Set-DnsClientServerAddress -InterfaceIndex `$_.InterfaceIndex -ServerAddresses `$dns
    }
}
`$hostsPath = '$HostsPath'
`$blockFile = '$BlockFile'
if ((Test-Path `$blockFile) -and -not ((Get-Content `$hostsPath -Raw) -match '# BEGIN PURESHIELD MANAGED BLOCK')) {
    attrib -R `$hostsPath | Out-Null
    `$c = Get-Content `$hostsPath -Raw
    (`$c.TrimEnd() + "`r`n`r`n" + (Get-Content `$blockFile -Raw)) | Set-Content -Path `$hostsPath -Encoding UTF8
    attrib +R `$hostsPath | Out-Null
    ipconfig /flushdns | Out-Null
}
"@
$wdCode | Set-Content -Path $WatchdogPs1 -Encoding UTF8

$action  = New-ScheduledTaskAction -Execute "powershell.exe" -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$WatchdogPs1`""
$trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5) -RepetitionDuration ([TimeSpan]::MaxValue)
Register-ScheduledTask -TaskName "PureShield-Watchdog" -Action $action -Trigger $trigger -User "SYSTEM" -RunLevel Highest -Force | Out-Null

ipconfig /flushdns | Out-Null
Write-Host ""
Write-Host "PureShield is ACTIVE on Windows! Restart open browsers to apply DoH locks." -ForegroundColor Green
