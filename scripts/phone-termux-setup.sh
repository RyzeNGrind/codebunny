#!/data/data/com.termux/files/usr/bin/bash
# scripts/phone-termux-setup.sh
# Run this on the Android phone inside Termux to set up an OpenSSH server
# so the NixOS PC can connect to the phone over LAN or Tailscale WAN.
#
# Usage:
#   bash phone-termux-setup.sh
#
# Prerequisites:
#   - Termux installed from F-Droid or GitHub (NOT the Play Store version)
#   - Phone and PC on the same WiFi (or Tailscale installed on both)

set -euo pipefail

echo "📱 Termux SSH Setup for NixOS PC Access"
echo "========================================"

# 1. Update Termux package lists and upgrade installed packages
echo ""
echo "[1/6] Updating Termux packages..."
pkg update -y && pkg upgrade -y

# 2. Install OpenSSH
echo ""
echo "[2/6] Installing OpenSSH..."
pkg install openssh -y

# 3. Generate an ed25519 SSH key pair (skip if already present)
echo ""
echo "[3/6] Generating SSH key pair..."
mkdir -p ~/.ssh
chmod 700 ~/.ssh
if [ ! -f ~/.ssh/id_ed25519 ]; then
  ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N "" -C "$(whoami)@termux"
  echo "  ✅ Key generated."
else
  echo "  ℹ️  Key already exists – skipping generation."
fi

# 4. Prompt user to set a password (required to allow first-time key copy)
echo ""
echo "[4/6] Setting SSH login password..."
echo "      (You can use this password with 'ssh-copy-id' from the PC.)"
passwd

# 5. Start the SSH daemon on port 8022
echo ""
echo "[5/6] Starting SSH daemon on port 8022..."
# Kill any existing sshd first to avoid port conflicts
pkill sshd 2>/dev/null || true
sshd
echo "  ✅ sshd started."

# 6. Display connection summary
echo ""
echo "[6/6] Setup complete!"
echo "========================================"
PHONE_IP=$(ifconfig 2>/dev/null | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | head -1 || ip addr show | grep 'inet ' | grep -v '127.0.0.1' | awk '{print $2}' | cut -d/ -f1 | head -1)
PHONE_USER=$(whoami)
echo ""
echo "Connection details:"
echo "  IP address : ${PHONE_IP:-<run ifconfig to find your IP>}"
echo "  Port       : 8022"
echo "  Username   : ${PHONE_USER}"
echo ""
echo "Public key (add this to your PC's ~/.ssh/authorized_keys):"
cat ~/.ssh/id_ed25519.pub
echo ""
echo "From PC, connect with:"
echo "  ssh -p 8022 ${PHONE_USER}@${PHONE_IP:-<phone-ip>}"
echo ""
echo "Or copy your PC's public key to the phone with:"
echo "  ssh-copy-id -p 8022 ${PHONE_USER}@${PHONE_IP:-<phone-ip>}"
echo ""
echo "To keep sshd running after Termux restarts, add it to ~/.bashrc:"
echo "  echo 'sshd' >> ~/.bashrc"
