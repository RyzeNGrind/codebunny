#!/usr/bin/env bash
# scripts/validate-phone-ssh.sh
# Standalone phone SSH validation script (mirrors the NixOS module helper).
# Can be run on any machine that has SSH and nc available.
#
# Usage:
#   PHONE_IP=192.168.1.100 bash validate-phone-ssh.sh
#   # or set defaults below and run directly:
#   bash validate-phone-ssh.sh

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────────────
PHONE_IP="${PHONE_IP:-192.168.1.100}"
PHONE_PORT="${PHONE_PORT:-8022}"
SSH_USER="${SSH_USER:-ryze}"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/id_ed25519}"
# ───────────────────────────────────────────────────────────────────────────

echo "📱 Validating phone SSH access"
echo "  Phone : ${PHONE_IP}:${PHONE_PORT}"
echo "  User  : ${SSH_USER}"
echo "  Key   : ${SSH_KEY}"
echo ""

PASS=0
FAIL=0

ok()   { echo "  ✅ $*"; (( PASS++ )) || true; }
fail() { echo "  ❌ $*"; (( FAIL++ )) || true; }
warn() { echo "  ⚠️  $*"; }

# 1. LAN reachability
echo "[1/5] Checking LAN connectivity to ${PHONE_IP}..."
if ping -c 1 -W 3 "${PHONE_IP}" >/dev/null 2>&1; then
  ok "LAN reachable"
else
  fail "Phone not reachable – check WiFi connection"
  exit 1
fi

# 2. SSH port open
echo "[2/5] Checking SSH port ${PHONE_PORT}..."
if nc -zw 5 "${PHONE_IP}" "${PHONE_PORT}" 2>/dev/null; then
  ok "Port ${PHONE_PORT} open"
else
  fail "SSH port not open – run 'sshd' in Termux"
  exit 1
fi

# 3. SSH connection (key-based)
echo "[3/5] Testing SSH connection..."
SSH_OPTS=(
  -o BatchMode=yes
  -o ConnectTimeout=10
  -o StrictHostKeyChecking=no
  -o UserKnownHostsFile=/dev/null
  -i "${SSH_KEY}"
  -p "${PHONE_PORT}"
)
if ssh "${SSH_OPTS[@]}" "${SSH_USER}@${PHONE_IP}" "echo 'SSH working'" >/dev/null 2>&1; then
  ok "SSH key authentication successful"
else
  fail "SSH auth failed – ensure the public key is in Termux's ~/.ssh/authorized_keys"
  exit 1
fi

# 4. Tailscale WAN access (best-effort)
echo "[4/5] Testing Tailscale WAN access..."
if command -v tailscale >/dev/null 2>&1 && systemctl is-active --quiet tailscale 2>/dev/null; then
  TAILSCALE_IP=$(tailscale ip -4 2>/dev/null | head -1 || true)
  if [ -n "${TAILSCALE_IP}" ]; then
    if ssh "${SSH_OPTS[@]}" "${SSH_USER}@${TAILSCALE_IP}" "echo 'WAN SSH working'" >/dev/null 2>&1; then
      ok "Tailscale WAN SSH reachable (${TAILSCALE_IP})"
    else
      warn "WAN access failed – install Tailscale on the phone"
    fi
  else
    warn "Could not determine Tailscale IP"
  fi
else
  warn "Tailscale not running – skipping WAN test"
fi

# 5. Cross-platform connection info
echo "[5/5] Cross-platform connection info:"
echo "  Termius  : ssh://${PHONE_IP}:${PHONE_PORT}"
echo "  JuiceSSH : ${PHONE_IP}:${PHONE_PORT}"
echo "  OpenSSH  : ssh -p ${PHONE_PORT} ${SSH_USER}@${PHONE_IP}"

# Summary
echo ""
if [ "${FAIL}" -gt 0 ]; then
  echo "❌ Validation failed (${FAIL} error(s), ${PASS} passed)"
  exit 1
else
  echo "✅ Phone SSH validation complete! (${PASS} checks passed)"
fi
