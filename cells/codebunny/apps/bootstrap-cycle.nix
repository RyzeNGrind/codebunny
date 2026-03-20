# cells/codebunny/apps/bootstrap-cycle.nix
#
# Autonomous self-improvement bootstrap loop.  Run with `nix run .#bootstrap-cycle`.
# Pass `--dry-run` to skip side-effecting steps (creating PRs, sleeping).
{ pkgs, lib, self }:

let
  # Import sibling scripts so we can embed their store paths rather than
  # executing raw .nix source files at runtime.
  analyzeCodebase = import ./analyze-codebase.nix { inherit pkgs lib self; };
  researchLatest  = import ./research-latest.nix  { inherit pkgs lib self; };
in

pkgs.writeShellScript "bootstrap-cycle" ''
  set -euo pipefail

  DRY_RUN=0
  for arg in "$@"; do
    [ "$arg" = "--dry-run" ] && DRY_RUN=1
  done

  announce() { echo "[BOOTSTRAP $(date -u +%H:%M:%SZ)] $*"; }

  run_cycle() {
    announce "Starting autonomous cycle..."

    # ── Phase 1: Self-diagnosis ──────────────────────────────────────────────
    announce "1/5 Running self-diagnostics..."
    if command -v nix > /dev/null 2>&1 && [ "$DRY_RUN" -eq 0 ]; then
      nix flake check . --no-warn-dirty 2>&1 || {
        announce "Self-check failed — attempting auto-heal..."
        # Best-effort: re-evaluate the flake to surface errors
        nix flake show . --no-warn-dirty 2>&1 || true
      }
    else
      announce "  (skipped in dry-run or nix not available)"
    fi

    # ── Phase 2: Performance analysis ───────────────────────────────────────
    announce "2/5 Analysing codebase..."
    METRICS_TMP=$(mktemp /tmp/codebunny-metrics.XXXXXX.json)
    if ${analyzeCodebase} > "$METRICS_TMP" 2>/dev/null; then
      SUGGESTION_COUNT=$(${pkgs.jq}/bin/jq '.suggestions | length' "$METRICS_TMP")
    else
      announce "  Analysis step failed — treating as 0 suggestions"
      SUGGESTION_COUNT=0
    fi

    # ── Phase 3: Research latest best practices ──────────────────────────────
    announce "3/5 Researching improvements (dry-run=$DRY_RUN)..."
    if [ "$DRY_RUN" -eq 0 ]; then
      ${researchLatest} \
        --query "Nix flake optimization 2026" \
        --query "divnix/std best practices" \
        --query "MCP server performance" \
        --output /tmp/research.json 2>/dev/null || \
        announce "  Research step failed (non-fatal)"
    else
      announce "  (skipped in dry-run)"
    fi

    # ── Phase 4: Generate improvement PRs ───────────────────────────────────
    announce "4/5 Generating improvements ($SUGGESTION_COUNT suggestion(s))..."
    if [ "$SUGGESTION_COUNT" -gt 0 ] && [ "$DRY_RUN" -eq 0 ]; then
      ${pkgs.gh}/bin/gh api /repos/RyzeNGrind/codebunny/issues \
        -f title="chore: automated optimisation from self-analysis ($(date -u +%Y-%m-%d))" \
        -f body="$(cat "$METRICS_TMP")" || \
        announce "  Failed to create improvement issue (non-fatal)"
    else
      announce "  No improvements to submit (or dry-run active)"
    fi
    rm -f "$METRICS_TMP"

    # ── Phase 5: Validate nothing is broken ─────────────────────────────────
    announce "5/5 Validating flake integrity..."
    if command -v nix > /dev/null 2>&1 && [ "$DRY_RUN" -eq 0 ]; then
      nix flake show . --no-warn-dirty > /dev/null 2>&1 && \
        announce "  Flake integrity: OK ✓" || \
        announce "  WARNING: flake show reported an issue"
    else
      announce "  (skipped in dry-run or nix not available)"
    fi

    announce "Cycle complete."
  }

  if [ "$DRY_RUN" -eq 1 ]; then
    announce "DRY-RUN mode — side effects are disabled."
    run_cycle
  else
    # Continuous loop with 6-hour sleep between cycles
    while true; do
      run_cycle
      announce "Sleeping for 6 h before next cycle..."
      sleep 21600
    done
  fi
''
