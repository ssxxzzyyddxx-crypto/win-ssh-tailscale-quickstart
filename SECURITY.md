# Security & Authorized Use Policy

## 1. Strictly Authorized Use Only
This repository is intended **exclusively** for setting up remote SSH access on Windows workstations that you **own** or for which you have **explicit authorization from the owner/administrator** (for example, authorized academic or team compute workstations).

**Prohibited uses:**
- Never deploy these scripts on any machine without the explicit knowledge and consent of its owner or administrator.
- Never use these scripts to bypass institutional security controls, firewalls, or access policies.
- Never hide or obscure active remote access services from the machine's owner; transparent operation and clean uninstallation (`uninstall_win_sshd_tailscale.ps1`) are mandatory.

## 2. Built-In Hardening Defaults
1. **Key-only authentication**: `PasswordAuthentication no` and `PubkeyAuthentication yes` are enforced in `sshd_config`, verified via `sshd.exe -t` before restarting `sshd`.
2. **Per-host isolated keys**: Generate a dedicated `ed25519` keypair for each host. Keep the private key strictly on your controller machine with restricted ACLs; never commit private keys, host IPs, or connection cards to Git.
3. **One-way control**: Enable `tailscale set --shields-up=true` on your controller machine so target workstations cannot initiate inbound connections back to your controller.
4. **Tailscale-only firewall by default**: `setup_win_sshd_tailscale.ps1` defaults to `-TailscaleOnly $true`, restricting inbound TCP port `22` to the Tailscale CGNAT range (`100.64.0.0/10`) rather than exposing port `22` to the open LAN or internet.
5. **Strict Windows Admin ACL**: For accounts in the `Administrators` group, Windows OpenSSH reads `C:\ProgramData\ssh\administrators_authorized_keys`, which is locked down to `Administrators:F` and `SYSTEM:F` only (`icacls /inheritance:r`).

## 3. Shared Workstation Etiquette (Recommended)
When running compute workloads on a shared lab/team machine with permission:
- Keep all compute directories, `TEMP`, `TMP`, and scratch files on a dedicated data drive (never fill the `C:` system drive).
- Run compute jobs at `BelowNormal` (or `Idle` when others are active) with explicit CPU/RAM caps.
- Never modify or delete other users' files.
