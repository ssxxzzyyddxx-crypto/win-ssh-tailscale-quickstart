$ErrorActionPreference = "Continue"
$here = $PSScriptRoot
$installDir = "C:\OpenSSH-Quickstart"
if (Test-Path "D:\OpenSSH-Quickstart") { $installDir = "D:\OpenSSH-Quickstart" }
if (Test-Path "E:\OpenSSH-Quickstart") { $installDir = "E:\OpenSSH-Quickstart" }

& (Join-Path $here "uninstall_win_sshd_tailscale.ps1") -InstallDir $installDir
Write-Host "`nPress Enter to close this window..."
Read-Host | Out-Null
