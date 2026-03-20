# Phone SSH Setup Guide

Connect your Android phone running [Termux](https://f-droid.org/packages/com.termux/)
to your NixOS PC over local WiFi or Tailscale WAN using SSH.

---

## Architecture

```
Android Phone (Termux sshd :8022)
        │
        │  LAN (same WiFi)
        ▼
   NixOS PC ──► Tailscale ──► phone (WAN, optional)
        │
        └──► validate-phone-ssh / wake-test.sh
```

---

## Prerequisites

| Device | Requirement |
|--------|-------------|
| Phone  | Termux from **F-Droid or GitHub** (not Play Store) |
| Phone  | OpenSSH (`pkg install openssh`) |
| Phone  | Same WiFi as the PC (or Tailscale on both) |
| PC     | NixOS with `services.phone-ssh.enable = true` |
| PC     | SSH key pair at `~/.ssh/id_ed25519` |

---

## Phone Setup (Termux)

### Quick setup (recommended)

Copy and run the setup script from the PC:

```bash
# From the PC (first connection uses password auth)
scp scripts/phone-termux-setup.sh <phone-ip>:~/
ssh -p 8022 <phone-user>@<phone-ip> "bash phone-termux-setup.sh"
```

### Manual steps

```bash
# In Termux on the phone

# 1. Update and install OpenSSH
pkg update && pkg upgrade -y
pkg install openssh -y

# 2. Generate an SSH key
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""

# 3. Set a password (needed for first-time key copy)
passwd

# 4. Start sshd on port 8022
sshd

# 5. Find the phone's IP
ifconfig | grep 'inet '

# 6. Optional: auto-start sshd on Termux launch
echo 'sshd' >> ~/.bashrc
```

---

## PC Setup (NixOS)

### 1. Enable the phone-ssh module

Add to your NixOS configuration (e.g. `cells/infra/nixosConfigurations/pc.nix`):

```nix
services.phone-ssh = {
  enable    = true;
  phoneIP   = "192.168.1.100";   # from Termux: ifconfig
  phonePort = 8022;              # Termux default
  user      = "ryze";
  autoDiscovery = false;         # optional LAN scanner
};
```

### 2. Rebuild

```bash
sudo nixos-rebuild switch
```

### 3. Copy your PC's public key to the phone

```bash
ssh-copy-id -p 8022 ryze@192.168.1.100
```

### 4. Test the connection

```bash
ssh phone           # uses the Host alias added by the module
# or
validate-phone-ssh  # runs the full 5-step validation
```

---

## WAN Access via Tailscale

1. Install Tailscale on the phone:
   ```bash
   # Termux
   pkg install tailscale
   tailscale up
   ```
2. On the PC, `tailscale ssh` must be enabled (set by `extraUpFlags = ["--ssh"]`).
3. The `validate-phone-ssh` script will automatically test WAN access when
   Tailscale is running.

---

## LAN Auto-Discovery

Set `autoDiscovery = true` in the NixOS module to enable a systemd service
that scans the `192.168.1.0/24` subnet every 5 minutes for a Termux sshd
and updates `/etc/hosts` with `phone → <discovered-ip>`.

> **Note:** Requires `nmap` and elevated capabilities (`CAP_DAC_OVERRIDE`).

---

## Troubleshooting

| Symptom | Fix |
|---------|-----|
| `ping` fails | Ensure phone and PC are on the same WiFi SSID |
| Port 8022 closed | Run `sshd` in Termux; check `pkill sshd && sshd` |
| Auth fails (key) | Run `ssh-copy-id -p 8022 ryze@<phone-ip>` |
| WAN unreachable | Install and connect Tailscale on the phone |
| IP changed after reconnect | Use auto-discovery or set a static DHCP lease |

---

## Cross-Platform Clients

| App | Connection string |
|-----|-------------------|
| OpenSSH | `ssh -p 8022 ryze@192.168.1.100` |
| Termius | `ssh://192.168.1.100:8022` |
| JuiceSSH | Host: `192.168.1.100`, Port: `8022` |
| Blink Shell | `ssh ryze@192.168.1.100 -p 8022` |

---

## Wake Test Integration

The `scripts/wake-test.sh` step **[9/10]** automatically runs
`validate-phone-ssh` (or the standalone script) as part of the full-stack
wake test.  Run it after waking your machine:

```bash
bash scripts/wake-test.sh
```
