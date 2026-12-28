<#
.SYNOPSIS
    Pre-download official Win32-OpenSSH and Tailscale installers on a fast-network PC
    to avoid slow campus/restricted-network downloads on the target Windows host.

.NOTES
    AUTHORIZED USE ONLY. See SECURITY.md.
#>
param(
    [string]$OutDir = (Join-Path $PSScriptRoot "offline_bundle"),
    [string]$Proxy = "",
    [string]$OpenSshUrl = "https://github.com/PowerShell/Win32-OpenSSH/releases/download/10.4.0.0p1-Preview/OpenSSH-Win64.zip",
    [string]$TailscaleUrl = "https://pkgs.tailscale.com/stable/tailscale-setup-latest-amd64.msi"
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if (-not (Test-Path $OutDir)) {
    New-Item -ItemType Directory -Path $OutDir -Force | Out-Null
}

function Download-Fast {
    param([string]$Url, [string]$OutFile, [string]$ProxyUrl)
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        $argsList = @("-fL", "--retry", "3", "--retry-delay", "2", "-C", "-", "-o", $OutFile)
        if ($ProxyUrl) { $argsList += @("-x", $ProxyUrl) }
        $argsList += $Url
        Write-Host "[curl] Downloading $Url -> $OutFile" -ForegroundColor Cyan
        & $curl.Source @argsList
        if ($LASTEXITCODE -ne 0) { throw "curl.exe failed with exit code $LASTEXITCODE for $Url" }
    } else {
        Write-Host "[Invoke-WebRequest] Downloading $Url -> $OutFile" -ForegroundColor Cyan
        $iwrParams = @{ Uri = $Url; OutFile = $OutFile; UseBasicParsing = $true }
        if ($ProxyUrl) { $iwrParams.Proxy = $ProxyUrl }
        Invoke-WebRequest @iwrParams
    }
}

$sshZip = Join-Path $OutDir "OpenSSH-Win64.zip"
$tsMsi  = Join-Path $OutDir "tailscale-setup-latest-amd64.msi"

Download-Fast -Url $OpenSshUrl -OutFile $sshZip -ProxyUrl $Proxy

# Fast-path: if Tailscale is already installed on this Windows PC, reuse the
# signed official MSI from C:\Windows\Installer in 1 second (avoids slow 160MB download)
$reusedMsi = $false
if (-not (Test-Path $tsMsi) -and (Test-Path "C:\Windows\Installer")) {
    try {
        $wi = New-Object -ComObject WindowsInstaller.Installer
        $candidates = Get-ChildItem "C:\Windows\Installer" -Filter "*.msi" -Force -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 25MB }
        foreach ($cand in $candidates) {
            try {
                $db = $wi.GetType().InvokeMember("OpenDatabase", "InvokeMethod", $null, $wi, @($cand.FullName, 0))
                $v  = $db.GetType().InvokeMember("OpenView", "InvokeMethod", $null, $db, @("SELECT Value FROM Property WHERE Property='ProductName'"))
                $v.GetType().InvokeMember("Execute", "InvokeMethod", $null, $v, $null) | Out-Null
                $r  = $v.GetType().InvokeMember("Fetch", "InvokeMethod", $null, $v, $null)
                $pn = if ($r) { $r.GetType().InvokeMember("StringData", "GetProperty", $null, $r, 1) } else { "" }
                if ($pn -match "Tailscale") {
                    $sig = Get-AuthenticodeSignature $cand.FullName
                    if ($sig.Status -eq "Valid" -and $sig.SignerCertificate.Subject -match "Tailscale") {
                        Write-Host "[Cache Reuse] Copying verified Tailscale MSI from $($cand.FullName) ..." -ForegroundColor Green
                        Copy-Item $cand.FullName $tsMsi -Force
                        $reusedMsi = $true
                        break
                    }
                }
            } catch {}
        }
    } catch {}
}
if (-not $reusedMsi) {
    Download-Fast -Url $TailscaleUrl -OutFile $tsMsi -ProxyUrl $Proxy
}

$sumPath = Join-Path $OutDir "SHA256SUMS.txt"
$sums = @(
    "$((Get-FileHash $sshZip -Algorithm SHA256).Hash.ToLower())  OpenSSH-Win64.zip"
    "$((Get-FileHash $tsMsi  -Algorithm SHA256).Hash.ToLower())  tailscale-setup-latest-amd64.msi"
)
Set-Content -Path $sumPath -Value $sums -Encoding ascii

Write-Host "`n[OK] Offline bundle ready at: $OutDir" -ForegroundColor Green
Get-ChildItem $OutDir | Select-Object Name, @{N="SizeMB";E={[math]::Round($_.Length/1MB,2)}} | Format-Table -AutoSize
Get-Content $sumPath
