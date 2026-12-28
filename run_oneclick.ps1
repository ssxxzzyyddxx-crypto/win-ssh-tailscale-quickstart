<#
.SYNOPSIS
    Elevated wrapper invoked by 1_CLICK_SETUP.bat (auto-locates .pub key,
    selects non-C drive, runs setup_win_sshd_tailscale.ps1, saves receipt).
#>
$ErrorActionPreference = "Stop"
$here = $PSScriptRoot

try {
    $pub = Get-ChildItem -Path $here -Filter "*.pub" -File | Select-Object -First 1
    if (-not $pub) {
        throw "No .pub public key file found in $here"
    }

    $installDir = "C:\OpenSSH-Quickstart"
    if (Test-Path "D:\") { $installDir = "D:\OpenSSH-Quickstart" }
    if (Test-Path "E:\") { $installDir = "E:\OpenSSH-Quickstart" }

    $bundleDir = Join-Path $here "offline_bundle"
    $receiptFile = Join-Path $here "SETUP_RECEIPT.txt"

    Write-Host "============================================================================" -ForegroundColor Cyan
    Write-Host " Win-SSH + Tailscale One-Click Setup (Authorized Use Only)" -ForegroundColor Cyan
    Write-Host " Public Key : $($pub.FullName)" -ForegroundColor Cyan
    Write-Host " Install Dir: $installDir" -ForegroundColor Cyan
    Write-Host "============================================================================`n" -ForegroundColor Cyan

    & (Join-Path $here "setup_win_sshd_tailscale.ps1") `
        -PubKeyFile $pub.FullName `
        -InstallDir $installDir `
        -BundleDir $bundleDir `
        -ReceiptFile $receiptFile

    Write-Host "`n============================================================================" -ForegroundColor Green
    Write-Host " ALL DONE! Please send SETUP_RECEIPT.txt (or a screenshot) back." -ForegroundColor Green
    Write-Host "============================================================================" -ForegroundColor Green
} catch {
    Write-Host "`n[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkRed
}

Write-Host "`nPress Enter to close this window..."
Read-Host | Out-Null
