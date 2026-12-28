#Requires -RunAsAdministrator
<#
.SYNOPSIS
    Cleanly removes the Win32-OpenSSH service and firewall rule installed by
    setup_win_sshd_tailscale.ps1.
#>
param(
    [string]$InstallDir = "D:\OpenSSH-Quickstart",
    [switch]$RemoveInstallDir
)

$ErrorActionPreference = "Continue"

Write-Host "[1/3] Removing firewall rule OpenSSH-Server-In-TCP..." -ForegroundColor Cyan
Get-NetFirewallRule -Name "OpenSSH-Server-In-TCP" -ErrorAction SilentlyContinue | Remove-NetFirewallRule -ErrorAction SilentlyContinue

Write-Host "[2/3] Stopping & uninstalling sshd service..." -ForegroundColor Cyan
$uninst = Join-Path $InstallDir "OpenSSH\uninstall-sshd.ps1"
if (Test-Path $uninst) {
    & $uninst
} else {
    Stop-Service sshd -Force -ErrorAction SilentlyContinue
    sc.exe delete sshd | Out-Null
}

if ($RemoveInstallDir -and (Test-Path $InstallDir)) {
    Write-Host "[3/3] Removing $InstallDir ..." -ForegroundColor Cyan
    Remove-Item -Path $InstallDir -Recurse -Force
} else {
    Write-Host "[3/3] Left $InstallDir on disk (pass -RemoveInstallDir to delete)." -ForegroundColor Yellow
}

Write-Host "[DONE] OpenSSH server rollback complete." -ForegroundColor Green
