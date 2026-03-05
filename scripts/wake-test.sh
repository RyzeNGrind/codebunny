#!/usr/bin/env bash
# scripts/wake-test.sh
# Full-stack wake test for CodeBunny including Cursor Pro 2.6 features.
# Run this after waking the machine to verify all services are operational.
#
# Usage:
#   bash wake-test.sh
#   PHONE_IP=192.168.1.100 bash wake-test.sh

set -euo pipefail

PASS=0
FAIL=0

ok()      { echo "  ✅ $*"; (( PASS++ )) || true; }
fail()    { echo "  ❌ $*"; (( FAIL++ )) || true; }
warn()    { echo "  ⚠️  $*"; }
section() { echo ""; echo "──────────────────────────────────────────────"; echo "$*"; }

echo "🐰 CodeBunny Wake Test"
echo "  $(date -u '+%Y-%m-%dT%H:%M:%SZ')"

# ── [1/15] System health ───────────────────────────────────────────────────
section "[1/15] System health"
systemctl is-system-running --quiet 2>/dev/null && ok "systemd healthy" || warn "systemd degraded – check 'systemctl --failed'"

# ── [2/15] Network ─────────────────────────────────────────────────────────
section "[2/15] Network connectivity"
if ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; then
  ok "Internet reachable (1.1.1.1)"
else
  fail "No internet access"
fi

# ── [3/15] Tailscale ───────────────────────────────────────────────────────
section "[3/15] Tailscale"
if systemctl is-active --quiet tailscale 2>/dev/null; then
  ok "Tailscale service running"
  tailscale status --json 2>/dev/null | grep -q '"Online":true' \
    && ok "Tailscale node online" \
    || warn "Tailscale node offline – run 'tailscale up'"
else
  warn "Tailscale not active – WAN access unavailable"
fi

# ── [4/15] OpenSSH server ──────────────────────────────────────────────────
section "[4/15] OpenSSH server"
if systemctl is-active --quiet sshd 2>/dev/null; then
  ok "sshd running"
else
  fail "sshd not running"
fi

# ── [5/15] CodeBunny core ──────────────────────────────────────────────────
section "[5/15] CodeBunny core service"
if systemctl is-active --quiet codebunny 2>/dev/null; then
  ok "codebunny service running"
else
  warn "codebunny service not active"
fi

# ── [6/15] deebo MCP server ────────────────────────────────────────────────
section "[6/15] deebo MCP server"
if curl -sf http://localhost:8080/mcp/deebo/status >/dev/null 2>&1; then
  ok "deebo MCP responding"
else
  warn "deebo MCP not responding"
fi

# ── [7/15] chuck-norris MCP server ────────────────────────────────────────
section "[7/15] chuck-norris MCP server"
if curl -sf http://localhost:8080/mcp/chuck-norris/status >/dev/null 2>&1; then
  ok "chuck-norris MCP responding"
else
  warn "chuck-norris MCP not responding"
fi

# ── [8/15] CodeRabbit MCP integration ─────────────────────────────────────
section "[8/15] CodeRabbit MCP integration"
if curl -sf http://localhost:3001/sse >/dev/null 2>&1; then
  ok "CodeRabbit MCP SSE endpoint reachable"
else
  warn "CodeRabbit MCP not responding on :3001/sse"
fi

# ── [9/15] Phone SSH access ────────────────────────────────────────────────
section "[9/15] Phone SSH access"
if command -v validate-phone-ssh >/dev/null 2>&1; then
  validate-phone-ssh && ok "Phone SSH validation passed" || fail "Phone SSH validation failed"
elif [ -f "$(dirname "$0")/validate-phone-ssh.sh" ]; then
  bash "$(dirname "$0")/validate-phone-ssh.sh" \
    && ok "Phone SSH validation passed" \
    || fail "Phone SSH validation failed"
else
  warn "validate-phone-ssh not found – skipping"
fi

# ── [10/15] Full MCP stack chain ───────────────────────────────────────────
section "[10/15] Full MCP stack chain"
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

# ── [11/15] MCP App server ─────────────────────────────────────────────────
section "[11/15] MCP App server (Cursor Pro 2.6)"
if curl -sf http://localhost:3003/health >/dev/null 2>&1; then
  ok "MCP App server responding on :3003"
else
  warn "MCP App server not responding on :3003"
fi
if curl -sf https://mcp-apps.nixify.cloud/health >/dev/null 2>&1; then
  ok "MCP App server reachable via mcp-apps.nixify.cloud"
else
  warn "MCP App server not reachable via mcp-apps.nixify.cloud (may need ACME cert)"
fi

# ── [12/15] Background Agents ─────────────────────────────────────────────
section "[12/15] Background Agents (Cursor Pro 2.6)"
if systemctl is-active --quiet codebunny-agents 2>/dev/null; then
  ok "codebunny-agents service running"
else
  warn "codebunny-agents service not active"
fi

# ── [13/15] Plugin Marketplace ────────────────────────────────────────────
section "[13/15] Plugin Marketplace (Cursor Pro 2.6)"
if curl -sf http://localhost:8080/plugins/list >/dev/null 2>&1; then
  ok "Plugin marketplace API responding"
else
  warn "Plugin marketplace not responding on :8080/plugins/list"
fi

# ── [14/15] CLI Plan Mode ─────────────────────────────────────────────────
section "[14/15] CLI Plan Mode (Cursor Pro 2.6)"
if command -v codebunny >/dev/null 2>&1; then
  codebunny plan generate --task "Wake test" --output json >/dev/null 2>&1 \
    && ok "CLI plan mode operational" \
    || warn "CLI plan generate returned non-zero"
else
  warn "codebunny CLI not in PATH – skipping plan mode check"
fi

# ── [15/15] Browser Agent ─────────────────────────────────────────────────
section "[15/15] Browser Agent (Cursor Pro 2.6)"
if command -v codebunny >/dev/null 2>&1; then
  codebunny browser test --url "http://localhost:3000" --headless >/dev/null 2>&1 \
    && ok "Browser agent operational" \
    || warn "Browser agent test failed (localhost:3000 may not be running)"
else
  warn "codebunny CLI not in PATH – skipping browser agent check"
fi

# ── Summary ────────────────────────────────────────────────────────────────
echo ""
echo "══════════════════════════════════════════════"
if [ "${FAIL}" -gt 0 ]; then
  echo "❌ Wake test finished with ${FAIL} failure(s)  (${PASS} passed)"
  echo "   Review the items above and fix before deploying."
  exit 1
else
  echo "✅ Full stack operational – ${PASS} checks passed"
  echo "   CodeBunny + Cursor Pro 2.6 features – ready to go!"
fi
