#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Offline-first, zero-DISM Win32-OpenSSH (non-C: drive) + Tailscale setup for
    authorized Windows workstations.

.NOTES
    ⚠️ AUTHORIZED USE ONLY:
    Run this script ONLY on machines you own or have explicit owner/admin authorization
    to configure. Never commit private keys or real host receipts to Git. See SECURITY.md.
#>
param(
    [string]$PubKey = "",
    [string]$PubKeyFile = "",
    [string]$InstallDir = "D:\OpenSSH-Quickstart",
    [string]$BundleDir = "",
    [bool]$TailscaleOnly = $true,
    [string]$Proxy = "",
    [string]$OpenSshUrl = "https://github.com/PowerShell/Win32-OpenSSH/releases/download/10.4.0.0p1-Preview/OpenSSH-Win64.zip",
    [string]$TailscaleUrl = "https://pkgs.tailscale.com/stable/tailscale-setup-latest-amd64.msi",
    [string]$ReceiptFile = "",
    [switch]$SkipTailscale
)

$ErrorActionPreference = "Stop"
$ProgressPreference = "SilentlyContinue"
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

# Resolve public key
if (-not $PubKey -and $PubKeyFile) {
    if (-not (Test-Path $PubKeyFile)) { throw "PubKeyFile not found: $PubKeyFile" }
    $PubKey = (Get-Content -Path $PubKeyFile -Raw).Trim()
}
if (-not $PubKey -or $PubKey -notmatch '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-)\s+\S+') {
    throw "Valid SSH public key required via -PubKey or -PubKeyFile."
}

# Resolve offline bundle directory
if (-not $BundleDir) {
    $candidate = Join-Path $PSScriptRoot "offline_bundle"
    if (Test-Path $candidate) { $BundleDir = $candidate } else { $BundleDir = $PSScriptRoot }
}

if (-not (Test-Path $InstallDir)) {
    New-Item -ItemType Directory -Path $InstallDir -Force | Out-Null
}

function Download-Fast {
    param([string]$Url, [string]$OutFile, [string]$ProxyUrl)
    $curl = Get-Command curl.exe -ErrorAction SilentlyContinue
    if ($curl) {
        $argsList = @("-fL", "--retry", "3", "--retry-delay", "2", "-C", "-", "-o", $OutFile)
        if ($ProxyUrl) { $argsList += @("-x", $ProxyUrl) }
        $argsList += $Url
        & $curl.Source @argsList
        if ($LASTEXITCODE -ne 0) { throw "curl.exe failed ($LASTEXITCODE) downloading $Url" }
    } else {
        $iwrParams = @{ Uri = $Url; OutFile = $OutFile; UseBasicParsing = $true }
        if ($ProxyUrl) { $iwrParams.Proxy = $ProxyUrl }
        Invoke-WebRequest @iwrParams
    }
}

Write-Host "[1/6] Installing Win32-OpenSSH to $InstallDir\OpenSSH (bypassing DISM)..." -ForegroundColor Cyan
$sshDst = Join-Path $InstallDir "OpenSSH"
$sshSvc = Get-Service sshd -ErrorAction SilentlyContinue
if (-not $sshSvc) {
    $sshZip = Join-Path $BundleDir "OpenSSH-Win64.zip"
    if (-not (Test-Path $sshZip)) {
        $sshZip = Join-Path $InstallDir "OpenSSH-Win64.zip"
        if (-not (Test-Path $sshZip)) {
            Write-Host "  Offline OpenSSH-Win64.zip not found; downloading..." -ForegroundColor Yellow
            Download-Fast -Url $OpenSshUrl -OutFile $sshZip -ProxyUrl $Proxy
        }
    } else {
        Write-Host "  Using offline package: $sshZip" -ForegroundColor Green
    }

    if (Test-Path $sshDst) { Remove-Item $sshDst -Recurse -Force }
    Expand-Archive -Path $sshZip -DestinationPath $InstallDir -Force
    $extracted = Get-ChildItem -Path $InstallDir -Directory | Where-Object { $_.Name -like "OpenSSH-Win64*" } | Select-Object -First 1
    if ($extracted) { Rename-Item -Path $extracted.FullName -NewName "OpenSSH" }
    & (Join-Path $sshDst "install-sshd.ps1")
} else {
    Write-Host "  Existing sshd service detected ($($sshSvc.Status)); keeping binary." -ForegroundColor Yellow
}
Start-Service sshd
Set-Service -Name sshd -StartupType Automatic

Write-Host "[2/6] Installing authorized public key & locking Windows ACLs..." -ForegroundColor Cyan
$userSshDir = Join-Path $env:USERPROFILE ".ssh"
if (-not (Test-Path $userSshDir)) { New-Item -ItemType Directory -Path $userSshDir -Force | Out-Null }
$userAuth = Join-Path $userSshDir "authorized_keys"
if (-not (Test-Path $userAuth) -or -not ((Get-Content $userAuth -Raw) -match [regex]::Escape($PubKey))) {
    Add-Content -Path $userAuth -Value $PubKey -Encoding ascii
}

if (-not (Test-Path "C:\ProgramData\ssh")) { New-Item -ItemType Directory -Path "C:\ProgramData\ssh" -Force | Out-Null }
$adminAuth = "C:\ProgramData\ssh\administrators_authorized_keys"
if (-not (Test-Path $adminAuth) -or -not ((Get-Content $adminAuth -Raw) -match [regex]::Escape($PubKey))) {
    Add-Content -Path $adminAuth -Value $PubKey -Encoding ascii
}
icacls $adminAuth /inheritance:r /grant "Administrators:F" /grant "SYSTEM:F" | Out-Null

Write-Host "[3/6] Hardening sshd_config (key-only auth, disable password auth)..." -ForegroundColor Cyan
$cfgPath = "C:\ProgramData\ssh\sshd_config"
if (Test-Path $cfgPath) {
    $cfg = Get-Content $cfgPath -Raw
    $cfg = $cfg -replace '(?m)^#?\s*PubkeyAuthentication\s+.*$', 'PubkeyAuthentication yes'
    $cfg = $cfg -replace '(?m)^#?\s*PasswordAuthentication\s+.*$', 'PasswordAuthentication no'
    if ($cfg -notmatch '(?m)^PubkeyAuthentication yes') { $cfg += "`r`nPubkeyAuthentication yes`r`n" }
    if ($cfg -notmatch '(?m)^PasswordAuthentication no') { $cfg += "`r`nPasswordAuthentication no`r`n" }
    Set-Content -Path $cfgPath -Value $cfg -Encoding ascii

    $sshdExe = Join-Path $sshDst "sshd.exe"
    if (Test-Path $sshdExe) {
        & $sshdExe -t
        if ($LASTEXITCODE -ne 0) { throw "sshd_config syntax test failed!" }
    }
    Restart-Service sshd
}

Write-Host "[4/6] Checking / Installing Tailscale..." -ForegroundColor Cyan
$tsExe = Get-Command tailscale -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Source
if (-not $tsExe -and (Test-Path "C:\Program Files\Tailscale\tailscale.exe")) {
    $tsExe = "C:\Program Files\Tailscale\tailscale.exe"
}
if (-not $SkipTailscale) {
    if (-not $tsExe) {
        $msi = Join-Path $BundleDir "tailscale-setup-latest-amd64.msi"
        $cleanupMsi = $false
        if (-not (Test-Path $msi)) {
            $msi = Join-Path $InstallDir "tailscale-setup-latest-amd64.msi"
            $cleanupMsi = $true
            if (-not (Test-Path $msi)) {
                Write-Host "  Offline Tailscale MSI not found; downloading..." -ForegroundColor Yellow
                Download-Fast -Url $TailscaleUrl -OutFile $msi -ProxyUrl $Proxy
            }
        } else {
            Write-Host "  Using offline package: $msi" -ForegroundColor Green
        }
        Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn /norestart" -Wait
        if ($cleanupMsi) { Remove-Item $msi -Force -ErrorAction SilentlyContinue }
        $tsExe = "C:\Program Files\Tailscale\tailscale.exe"
    }
    if (Test-Path $tsExe) {
        Write-Host "  Running 'tailscale up --unattended' (complete sign-in in browser if prompted)..." -ForegroundColor Yellow
        & $tsExe up --unattended
    }
}

Write-Host "[5/6] Configuring Windows Firewall TCP 22..." -ForegroundColor Cyan
Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue
if ($TailscaleOnly) {
    New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd - Tailscale Only)" `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 `
        -RemoteAddress "100.64.0.0/10" -Profile Any | Out-Null
    Write-Host "  Firewall restricted to Tailscale CGNAT (100.64.0.0/10) only." -ForegroundColor Green
} else {
    New-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -DisplayName "OpenSSH Server (sshd)" `
        -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22 -Profile Any | Out-Null
    Write-Host "  Firewall allows TCP 22 on Any profile (Tailscale + LAN)." -ForegroundColor Yellow
}

$tsIp = if ($tsExe -and (Test-Path $tsExe)) { (& $tsExe ip -4 2>$null) } else { "(not installed)" }
$userName = $env:USERNAME
$lanIps = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notmatch '^(127\.|169\.254\.)' } |
    Select-Object InterfaceAlias, IPAddress | Format-Table -AutoSize | Out-String).Trim()

$receiptLines = @(
    "================ WIN-SSH + TAILSCALE RECEIPT ================"
    "TIME         : $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
    "WHOAMI       : $(whoami)"
    "USERNAME     : $userName"
    "HOSTNAME     : $env:COMPUTERNAME"
    "INSTALL_DIR  : $InstallDir"
    "SSHD_STATUS  : $((Get-Service sshd).Status)"
    "FIREWALL     : $(if ($TailscaleOnly) {'Tailscale-Only (100.64.0.0/10)'} else {'Any'})"
    "TAILSCALE_IP : $tsIp"
    "LAN_IPV4     :"
    $lanIps
    "TEST_CMD     : ssh -i <YOUR_PRIVATE_KEY> -o IdentitiesOnly=yes $userName@$tsIp `"whoami && hostname`""
    "============================================================="
)
$receiptText = $receiptLines -join "`r`n"

Write-Host "`n[6/6] SETUP COMPLETE! Verification receipt:" -ForegroundColor Green
Write-Host $receiptText

if ($ReceiptFile) {
    [System.IO.File]::WriteAllText($ReceiptFile, $receiptText + "`r`n", [System.Text.Encoding]::UTF8)
    Write-Host "`n[OK] Receipt saved to: $ReceiptFile" -ForegroundColor Green
}
