# cells/codebunny/apps/analyze-codebase.nix
#
# Uses the Python analysis script (scripts/analyze.py) together with
# tree-sitter to produce a structured JSON report of improvement opportunities.
{ pkgs, lib, self }:

pkgs.writeShellScript "analyze-codebase" ''
  set -euo pipefail

  WORKSPACE="''${CODEBUNNY_WORKSPACE:-$(mktemp -d)}"
  METRICS_FILE="$WORKSPACE/metrics.json"
  OUTPUT_FILE="''${CODEBUNNY_ANALYSIS_OUTPUT:-/tmp/improvements.json}"

  echo "[analyze] Collecting code metrics..." >&2

  # Emit basic structural metrics via nix eval (best-effort; safe to fail in CI)
  if command -v nix > /dev/null 2>&1; then
    nix eval --json --no-warn-dirty . 2>/dev/null \
      | ${pkgs.jq}/bin/jq '{ nix_outputs: keys }' > "$METRICS_FILE" \
      || echo '{"nix_outputs":[]}' > "$METRICS_FILE"
  else
    echo '{"nix_outputs":[]}' > "$METRICS_FILE"
  fi

  echo "[analyze] Running Python analyser..." >&2
  ${pkgs.python3}/bin/python3 ${self}/scripts/analyze.py \
    --input  "$METRICS_FILE" \
    --output "$OUTPUT_FILE"

  cat "$OUTPUT_FILE"
''
