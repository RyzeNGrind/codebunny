# cells/codebunny/apps/default.nix
#
# Aggregates all CodeBunny apps and exposes them in the format expected by
# `nix run .#<app>`.  Each entry must be `{ type = "app"; program = "..."; }`.
{ pkgs, lib, self }:

let
  analyzeCodebase   = import ./analyze-codebase.nix   { inherit pkgs lib self; };
  bootstrapCycle    = import ./bootstrap-cycle.nix    { inherit pkgs lib self; };
  researchLatest    = import ./research-latest.nix    { inherit pkgs lib self; };
  createImprovementPr = pkgs.writeShellScript "create-improvement-pr" ''
    set -euo pipefail
    ANALYSIS="''${1:-/tmp/analysis.json}"

    if [ ! -f "$ANALYSIS" ]; then
      echo "ERROR: analysis file not found: $ANALYSIS" >&2
      exit 1
    fi

    TITLE="chore: automated optimization from self-analysis ($(date -u +%Y-%m-%d))"
    BODY=$(cat "$ANALYSIS")

    ${pkgs.gh}/bin/gh api /repos/RyzeNGrind/codebunny/issues \
      -f title="$TITLE" \
      -f body="$BODY"
    echo "Improvement PR / issue created."
  '';

  iterateContinuously = pkgs.writeShellScript "iterate-continuously" ''
    set -euo pipefail

    while true; do
      echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Starting iteration cycle..."

      # 1. Self-analyse the codebase
      ${analyzeCodebase} > /tmp/analysis.json || {
        echo "WARN: analysis failed, skipping this cycle" >&2
        sleep 3600
        continue
      }

      # 2. Create improvement PR if suggestions exist
      SUGGESTION_COUNT=$(${pkgs.jq}/bin/jq '.suggestions | length' /tmp/analysis.json)
      if [ "$SUGGESTION_COUNT" -gt 0 ]; then
        echo "Found $SUGGESTION_COUNT suggestion(s) — creating improvement issue..."
        ${createImprovementPr} /tmp/analysis.json || \
          echo "WARN: failed to create improvement issue" >&2
      else
        echo "No suggestions found — codebase is healthy."
      fi

      echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Cycle complete.  Sleeping 1 h..."
      sleep 3600
    done
  '';

  codebunnyMetricsBin = (import ../packages/metrics.nix { inherit pkgs lib self; }).codebunny-metrics;
in
{
  # nix run .#analyze-codebase
  analyze-codebase = {
    type    = "app";
    program = toString analyzeCodebase;
  };

  # nix run .#bootstrap-cycle
  bootstrap-cycle = {
    type    = "app";
    program = toString bootstrapCycle;
  };

  # nix run .#research-latest
  research-latest = {
    type    = "app";
    program = toString researchLatest;
  };

  # nix run .#create-improvement-pr
  create-improvement-pr = {
    type    = "app";
    program = toString createImprovementPr;
  };

  # nix run .#iterate-continuously
  iterate-continuously = {
    type    = "app";
    program = toString iterateContinuously;
  };

  # nix run .#codebunny-metrics
  codebunny-metrics = {
    type    = "app";
    program = "${codebunnyMetricsBin}/bin/codebunny-metrics";
  };
}
