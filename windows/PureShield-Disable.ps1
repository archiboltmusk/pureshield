#Requires -RunAsAdministrator
$BeginMarker = "# BEGIN PURESHIELD MANAGED BLOCK"
$EndMarker   = "# END PURESHIELD MANAGED BLOCK"
$HostsPath   = Join-Path $env:SystemRoot "System32\drivers\etc\hosts"
$SupportDir  = Join-Path $env:ProgramData "PureShield"

Unregister-ScheduledTask -TaskName "PureShield-Watchdog" -Confirm:$false -ErrorAction SilentlyContinue

Get-NetAdapter | Where-Object { $_.Status -eq "Up" } | ForEach-Object {
    Set-DnsClientServerAddress -InterfaceIndex $_.InterfaceIndex -ResetServerAddresses -ErrorAction SilentlyContinue
}

if (Test-Path $HostsPath) {
    attrib -R $HostsPath | Out-Null
    $content = Get-Content -Path $HostsPath -Raw
    $pattern = "(?s)\r?\n?$([regex]::Escape($BeginMarker)).*?$([regex]::Escape($EndMarker))\r?\n?"
    ([regex]::Replace($content, $pattern, "`r`n")).TrimEnd() + "`r`n" | Set-Content -Path $HostsPath -Encoding UTF8
}

foreach ($key in @(
    "HKLM:\SOFTWARE\Policies\Google\Chrome",
    "HKLM:\SOFTWARE\Policies\Microsoft\Edge",
    "HKLM:\SOFTWARE\Policies\BraveSoftware\Brave"
)) {
    if (Test-Path $key) {
        Remove-ItemProperty -Path $key -Name "DnsOverHttpsMode","ForceGoogleSafeSearch","ForceYouTubeRestrict" -ErrorAction SilentlyContinue
    }
}
Remove-Item -Path "HKLM:\SOFTWARE\Policies\Mozilla\Firefox\DNSOverHTTPS" -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item -Path $SupportDir -Recurse -Force -ErrorAction SilentlyContinue
ipconfig /flushdns | Out-Null
Write-Host "PureShield removed cleanly. DNS reset to DHCP." -ForegroundColor Yellow
