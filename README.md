# Win-SSH + Tailscale Quickstart (Offline-First, Zero-DISM)

> **⚠️ AUTHORIZED USE ONLY**: Only use this toolkit on Windows machines you own or have explicit permission from the owner/administrator to manage. See [SECURITY.md](SECURITY.md) before running any script.

A lightweight, repeatable Windows PowerShell toolkit to establish secure, key-only SSH over Tailscale in **< 60 seconds**, specifically designed to overcome two common lab/campus Windows pain points:
1. **Slow or stalled `Add-WindowsCapability` / DISM & GitHub downloads** — bypasses DISM completely using the official standalone `Win32-OpenSSH` ZIP and supports an **offline pre-fetched bundle** so slow campus networks never block deployment.
2. **Tight `C:` drives & Windows Admin SSH gotchas** — installs OpenSSH onto a non-system drive (`D:\` / `E:\`), configures `C:\ProgramData\ssh\administrators_authorized_keys` with strict `icacls` permissions, disables password auth, and restricts TCP `22` to Tailscale (`100.64.0.0/10`) by default.

---

## Quick 3-Step Workflow

### Step 1 — On Your Controller PC (Fast Network)
1. Generate a dedicated `ed25519` keypair for the target workstation (never reuse or share private keys):
   ```powershell
   ssh-keygen -t ed25519 -f "$HOME\.ssh\target_pc_ed25519" -C "target-pc-isolated" -N ""
   ```
2. Enable one-way protection on your controller so target hosts cannot connect back:
   ```powershell
   tailscale set --shields-up=true
   ```
3. *(Recommended if target PC has slow GitHub/Tailscale access)* Pre-download the offline bundle once (supports optional `-Proxy`):
   ```powershell
   .\fetch_offline_bundle.ps1 -OutDir .\offline_bundle
   # Or with local HTTP proxy:
   .\fetch_offline_bundle.ps1 -OutDir .\offline_bundle -Proxy "http://127.0.0.1:8080"
   ```
4. Copy `setup_win_sshd_tailscale.ps1`, `uninstall_win_sshd_tailscale.ps1`, your **public key** (`target_pc_ed25519.pub` — **never** the private key!), and the `offline_bundle\` folder to the target PC (e.g., `D:\ssh_setup\`).

### Step 2 — On the Authorized Target Windows PC (1-Click, No Commands Needed!)
Copy `oneclick_setup.bat`, `oneclick_uninstall.bat`, `run_oneclick.ps1`, `run_uninstall.ps1`, `setup_win_sshd_tailscale.ps1`, `uninstall_win_sshd_tailscale.ps1`, your **public key** (`*.pub`), and `offline_bundle\` into one folder on the target PC, then:
1. Double-click **`oneclick_setup.bat`** and click **Yes** on the Administrator UAC prompt.
2. When Tailscale prints the `https://login.tailscale.com/a/...` URL, approve it in your browser.
3. Send back the generated **`SETUP_RECEIPT.txt`**.

*(Advanced CLI alternative — run in an Administrator PowerShell)*:
```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\setup_win_sshd_tailscale.ps1 `
    -PubKeyFile ".\target_pc_ed25519.pub" `
    -InstallDir "D:\OpenSSH-Quickstart" `
    -BundleDir ".\offline_bundle" `
    -ReceiptFile ".\SETUP_RECEIPT.txt"
```
- The script installs `Win32-OpenSSH` offline to a non-`C:` drive (`E:\` → `D:\` → `C:\`), locks down `administrators_authorized_keys`, disables password login, installs Tailscale, restricts firewall TCP `22` to `100.64.0.0/10`, and writes `SETUP_RECEIPT.txt`.
- **Speed tip**: `fetch_offline_bundle.ps1` automatically checks `C:\Windows\Installer` for a validly signed `Tailscale Inc.` MSI if Tailscale is already installed on your controller PC, reusing it in ~1 second instead of re-downloading 160 MB over throttled networks.
- **Line-ending note**: Keep `.bat` files in ASCII + Windows CRLF (`\r\n`).

### Step 3 — Verify From Your Controller PC
```powershell
ssh -i "$HOME\.ssh\target_pc_ed25519" -o IdentitiesOnly=yes <USERNAME>@<TAILSCALE_IP> "whoami && hostname"
```

---

## Clean Rollback / Uninstall
When remote access is no longer needed, run in an Administrator PowerShell on the target PC:
```powershell
Set-ExecutionPolicy -Scope Process Bypass -Force
.\uninstall_win_sshd_tailscale.ps1 -InstallDir "D:\OpenSSH-Quickstart"
```

## Files
- `fetch_offline_bundle.ps1`: Pre-downloads `OpenSSH-Win64.zip` + `tailscale-setup-latest-amd64.msi` with `curl.exe` resume/retry & writes `SHA256SUMS.txt`.
- `setup_win_sshd_tailscale.ps1`: Offline-first, zero-DISM installer + SSH key/ACL/firewall hardening + connection receipt.
- `uninstall_win_sshd_tailscale.ps1`: Cleanly removes `sshd` service and firewall rule.
- `SECURITY.md`: Mandatory authorization & hardening policy.
