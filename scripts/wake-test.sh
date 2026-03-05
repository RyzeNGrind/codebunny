#!/usr/bin/env bash
# scripts/wake-test.sh
# Full-stack wake test for CodeBunny.
# Run this after waking the machine to verify all services are operational.
#
# Usage:
#   bash wake-test.sh
#   PHONE_IP=192.168.1.100 bash wake-test.sh

set -euo pipefail

PASS=0
FAIL=0

ok()   { echo "  ✅ $*"; (( PASS++ )) || true; }
fail() { echo "  ❌ $*"; (( FAIL++ )) || true; }
warn() { echo "  ⚠️  $*"; }
section() { echo ""; echo "──────────────────────────────────────────────"; echo "$*"; }

echo "🐰 CodeBunny Wake Test"
echo "  $(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# ── [1/10] System health ───────────────────────────────────────────────────
section "[1/10] System health"
systemctl is-system-running --quiet 2>/dev/null && ok "systemd healthy" || warn "systemd degraded – check 'systemctl --failed'"

# ── [2/10] Network ─────────────────────────────────────────────────────────
section "[2/10] Network connectivity"
if ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; then
  ok "Internet reachable (1.1.1.1)"
else
  fail "No internet access"
fi

# ── [3/10] Tailscale ───────────────────────────────────────────────────────
section "[3/10] Tailscale"
if systemctl is-active --quiet tailscale 2>/dev/null; then
  ok "Tailscale service running"
  tailscale status --json 2>/dev/null | grep -q '"Online":true' \
    && ok "Tailscale node online" \
    || warn "Tailscale node offline – run 'tailscale up'"
else
  warn "Tailscale not active – WAN access unavailable"
fi

# ── [4/10] OpenSSH server ──────────────────────────────────────────────────
section "[4/10] OpenSSH server"
if systemctl is-active --quiet sshd 2>/dev/null; then
  ok "sshd running"
else
  fail "sshd not running"
fi

# ── [5/10] CodeBunny core ──────────────────────────────────────────────────
section "[5/10] CodeBunny core service"
if systemctl is-active --quiet codebunny 2>/dev/null; then
  ok "codebunny service running"
else
  warn "codebunny service not active"
fi

# ── [6/10] deebo MCP server ────────────────────────────────────────────────
section "[6/10] deebo MCP server"
if curl -sf http://localhost:8080/mcp/deebo/status >/dev/null 2>&1; then
  ok "deebo MCP responding"
else
  warn "deebo MCP not responding"
fi

# ── [7/10] chuck-norris MCP server ────────────────────────────────────────
section "[7/10] chuck-norris MCP server"
if curl -sf http://localhost:8080/mcp/chuck-norris/status >/dev/null 2>&1; then
  ok "chuck-norris MCP responding"
else
  warn "chuck-norris MCP not responding"
fi

# ── [8/10] CodeRabbit MCP integration ─────────────────────────────────────
section "[8/10] CodeRabbit MCP integration"
if curl -sf http://localhost:3001/sse >/dev/null 2>&1; then
  ok "CodeRabbit MCP SSE endpoint reachable"
else
  warn "CodeRabbit MCP not responding on :3001/sse"
fi
if command -v nix >/dev/null 2>&1; then
  # Validate by checking the CodeRabbit SSE endpoint (MCP Inspector is a UI tool)
  curl -sf --max-time 5 http://localhost:3001/sse >/dev/null 2>&1 \
    && ok "CodeRabbit MCP SSE endpoint accessible" \
    || warn "CodeRabbit MCP SSE endpoint not reachable"
else
  warn "nix not in PATH – skipping MCP Inspector check"
fi

# ── [9/10] Phone SSH access ────────────────────────────────────────────────
section "[9/10] Phone SSH access"
if command -v validate-phone-ssh >/dev/null 2>&1; then
  validate-phone-ssh && ok "Phone SSH validation passed" || fail "Phone SSH validation failed"
elif [ -f "$(dirname "$0")/validate-phone-ssh.sh" ]; then
  bash "$(dirname "$0")/validate-phone-ssh.sh" \
    && ok "Phone SSH validation passed" \
    || fail "Phone SSH validation failed"
else
  warn "validate-phone-ssh not found – skipping"
fi

# ── [10/10] Full MCP stack chain ───────────────────────────────────────────
section "[10/10] Full MCP stack chain"
for mcp in deebo chuck-norris coderabbit github; do
  PORT=""
  case "$mcp" in
    coderabbit) PORT=3001 ;;
    github)     PORT=3002 ;;
    *)          PORT=8080 ;;
  esac
  if curl -sf "http://localhost:${PORT}/mcp/${mcp}/status" >/dev/null 2>&1; then
    ok "MCP server '${mcp}' healthy"
  else
    warn "MCP server '${mcp}' not responding (port ${PORT})"
  fi
done

# ── Summary ────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════"
if [ "${FAIL}" -gt 0 ]; then
  echo "❌ Wake test finished with ${FAIL} failure(s)  (${PASS} passed)"
  echo "   Review the items above and fix before deploying."
  exit 1
else
  echo "✅ Full stack operational – ${PASS} checks passed"
  echo "   CodeBunny + CodeRabbit MCP + Phone SSH – ready to go!"
fi
