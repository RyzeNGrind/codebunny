#!/usr/bin/env bash
# scripts/wake-test.sh
#
# Full wake-test suite for CodeBunny.  Run this after a fresh clone to verify
# that all components are in a deployable state.
#
# Usage:
#   bash scripts/wake-test.sh [--no-nix] [--no-metrics] [--no-pr-sync]
#
# Exit code: 0 = all tests passed, non-zero = one or more failures.

set -euo pipefail

TIMESTAMP=$(date "+%a %b %e %H:%M %Z %Y")
PASS=0
FAIL=0
NO_NIX=0
NO_METRICS=0
NO_PR_SYNC=0

# ── Argument parsing ─────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --no-nix)       NO_NIX=1       ;;
    --no-metrics)   NO_METRICS=1   ;;
    --no-pr-sync)   NO_PR_SYNC=1   ;;
    -h|--help)
      echo "Usage: $0 [--no-nix] [--no-metrics] [--no-pr-sync]"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
  shift
done

# ── Helpers ──────────────────────────────────────────────────────────────────
ok()   { echo "✅ $*";  PASS=$((PASS + 1)); }
fail() { echo "❌ $*";  FAIL=$((FAIL + 1)); }

require_file() {
  local path="$1"
  local label="${2:-$1}"
  if [ -f "$path" ]; then
    ok "$label exists"
  else
    fail "$label missing (expected at $path)"
  fi
}

require_dir() {
  local path="$1"
  local label="${2:-$1}"
  if [ -d "$path" ]; then
    ok "$label exists"
  else
    fail "$label missing (expected at $path)"
  fi
}

# ── Header ───────────────────────────────────────────────────────────────────
echo ""
echo "🌅 CodeBunny Wake Test — $TIMESTAMP"
echo "────────────────────────────────────────────────────────────"
echo ""

# ── 1. Flake structure checks ────────────────────────────────────────────────
echo "── 1. Flake structure ───────────────────────────────────────"

require_file  flake.nix                                             "flake.nix"
require_dir   cells/codebunny                                       "cells/codebunny"
require_file  cells/codebunny/packages/default.nix                  "packages/default.nix"
require_file  cells/codebunny/packages/metrics.nix                  "packages/metrics.nix"
require_file  cells/codebunny/apps/default.nix                      "apps/default.nix"
require_file  cells/codebunny/apps/analyze-codebase.nix             "apps/analyze-codebase.nix"
require_file  cells/codebunny/apps/bootstrap-cycle.nix              "apps/bootstrap-cycle.nix"
require_file  cells/codebunny/apps/research-latest.nix              "apps/research-latest.nix"
require_file  cells/codebunny/nixosProfiles/default.nix             "nixosProfiles/default.nix"
require_file  cells/codebunny/nixosProfiles/monitoring.nix          "nixosProfiles/monitoring.nix"
require_file  cells/codebunny/nixosProfiles/async-iteration.nix     "nixosProfiles/async-iteration.nix"
require_file  cells/codebunny/devshells/default.nix                 "devshells/default.nix"
require_file  dashboards/codebunny.json                             "dashboards/codebunny.json"
require_file  scripts/analyze.py                                    "scripts/analyze.py"
require_file  scripts/pr-sync.sh                                    "scripts/pr-sync.sh"
echo ""

# ── 2. JSON validity ─────────────────────────────────────────────────────────
echo "── 2. JSON validity ─────────────────────────────────────────"
if command -v jq > /dev/null 2>&1; then
  if jq empty dashboards/codebunny.json 2>/dev/null; then
    ok "dashboards/codebunny.json is valid JSON"
  else
    fail "dashboards/codebunny.json is invalid JSON"
  fi
else
  echo "⚠️  jq not found — skipping JSON validation"
fi
echo ""

# ── 3. Python analyser smoke-test ────────────────────────────────────────────
echo "── 3. Python analyser smoke-test ────────────────────────────"
if command -v python3 > /dev/null 2>&1; then
  TMP_IN=$(mktemp /tmp/codebunny-test-in.XXXXXX.json)
  TMP_OUT=$(mktemp /tmp/codebunny-test-out.XXXXXX.json)
  echo '{"nix_outputs":["checks","packages","apps","nixosModules"]}' > "$TMP_IN"
  if python3 scripts/analyze.py --input "$TMP_IN" --output "$TMP_OUT" 2>/dev/null; then
    SCORE=$(jq -r '.score' "$TMP_OUT" 2>/dev/null || echo "?")
    ok "analyze.py: score=$SCORE/100"
  else
    fail "analyze.py exited with non-zero status"
  fi
  rm -f "$TMP_IN" "$TMP_OUT"
else
  echo "⚠️  python3 not found — skipping analyser smoke-test"
fi
echo ""

# ── 4. Shell script syntax ───────────────────────────────────────────────────
echo "── 4. Shell script syntax ───────────────────────────────────"
if command -v bash > /dev/null 2>&1; then
  for script in scripts/wake-test.sh scripts/pr-sync.sh; do
    if bash -n "$script" 2>/dev/null; then
      ok "$script: syntax OK"
    else
      fail "$script: syntax error"
    fi
  done
else
  echo "⚠️  bash not found — skipping syntax checks"
fi
echo ""

# ── 5. Nix flake checks ──────────────────────────────────────────────────────
if [ "$NO_NIX" -eq 0 ] && command -v nix > /dev/null 2>&1; then
  echo "── 5. Nix flake checks ──────────────────────────────────────"
  if nix flake check . --no-warn-dirty 2>&1 | tee /tmp/codebunny-nix-check.log; then
    CHECK_COUNT=$(grep -c "^checking" /tmp/codebunny-nix-check.log 2>/dev/null || echo "?")
    ok "Flake checks passed ($CHECK_COUNT checks run)"
  else
    FAIL_COUNT=$(grep -c "^error" /tmp/codebunny-nix-check.log 2>/dev/null || echo "?")
    fail "Flake checks failed ($FAIL_COUNT error(s) — see /tmp/codebunny-nix-check.log)"
  fi
  echo ""
fi

# ── 6. Self-referential checks ───────────────────────────────────────────────
if [ "$NO_NIX" -eq 0 ] && command -v nix > /dev/null 2>&1; then
  echo "── 6. Self-referential checks ───────────────────────────────"
  # Detect the Nix system string dynamically (e.g. x86_64-linux, aarch64-darwin)
  ARCH=$(uname -m)
  OS=$(uname -s | tr '[:upper:]' '[:lower:]')
  NIX_SYSTEM="${ARCH}-${OS}"
  for check in self-test flake-structure async-iteration monitoring-config backward-compat; do
    if nix build ".#checks.${NIX_SYSTEM}.${check}" --no-link --no-warn-dirty 2>/dev/null; then
      ok "checks.$check"
    else
      fail "checks.$check failed"
    fi
  done
  echo ""
fi

# ── 7. Async iteration dry-run ───────────────────────────────────────────────
if [ "$NO_NIX" -eq 0 ] && command -v nix > /dev/null 2>&1; then
  echo "── 7. Async iteration dry-run ───────────────────────────────"
  if nix run . -- bootstrap-cycle --dry-run 2>/dev/null; then
    ok "bootstrap-cycle --dry-run succeeded"
  else
    fail "bootstrap-cycle --dry-run failed"
  fi
  echo ""
fi

# ── 8. Metrics collection ────────────────────────────────────────────────────
if [ "$NO_METRICS" -eq 0 ] && [ "$NO_NIX" -eq 0 ] && command -v nix > /dev/null 2>&1; then
  echo "── 8. Metrics collection ────────────────────────────────────"
  echo "Testing codebunny-metrics..."
  if nix run .#codebunny-metrics 2>/dev/null | jq . > /dev/null; then
    ok "codebunny-metrics: JSON output valid"
  else
    fail "codebunny-metrics: failed or returned invalid JSON"
  fi
  echo ""
fi

# ── 9. PR sync check ─────────────────────────────────────────────────────────
if [ "$NO_PR_SYNC" -eq 0 ]; then
  echo "── 9. PR sync check ─────────────────────────────────────────"
  if command -v gh > /dev/null 2>&1 && command -v jq > /dev/null 2>&1; then
    if bash scripts/pr-sync.sh 2>/dev/null; then
      ok "pr-sync.sh: executed successfully"
    else
      fail "pr-sync.sh: exited with error"
    fi
  else
    echo "⚠️  gh or jq not found — skipping PR sync check"
  fi
  echo ""
fi

# ── Summary ──────────────────────────────────────────────────────────────────
TOTAL=$((PASS + FAIL))
echo "────────────────────────────────────────────────────────────"
if [ "$FAIL" -eq 0 ]; then
  echo "🐰 All $TOTAL checks passed — Ready for production"
  exit 0
else
  echo "🐰 $FAIL/$TOTAL checks failed"
  exit 1
fi
