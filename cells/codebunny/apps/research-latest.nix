# cells/codebunny/apps/research-latest.nix
#
# Research agent that queries the Perplexity API (or falls back to a local
# summary) for the latest best practices and writes them to an output file.
#
# Usage:
#   nix run .#research-latest -- \
#     --query "Nix flake optimization 2026" \
#     --query "divnix/std best practices" \
#     --output /tmp/research.json
{ pkgs, lib, self }:

pkgs.writeShellScript "research-latest" ''
  set -euo pipefail

  OUTPUT_FILE="/tmp/research.json"
  QUERIES=()

  # ── Argument parsing ───────────────────────────────────────────────────────
  while [ $# -gt 0 ]; do
    case "$1" in
      --query)
        shift
        QUERIES+=("$1")
        ;;
      --output)
        shift
        OUTPUT_FILE="$1"
        ;;
      *)
        echo "Unknown argument: $1" >&2
        exit 1
        ;;
    esac
    shift
  done

  if [ ''${#QUERIES[@]} -eq 0 ]; then
    echo "No queries provided — nothing to research." >&2
    echo '{"results":[]}' > "$OUTPUT_FILE"
    exit 0
  fi

  # ── Query Perplexity API (requires PERPLEXITY_KEY env var) ─────────────────
  RESULTS='[]'

  for query in "''${QUERIES[@]}"; do
    echo "[research] Querying: $query" >&2

    if [ -n "''${PERPLEXITY_KEY:-}" ]; then
      RESPONSE=$(${pkgs.curl}/bin/curl -sf \
        -X POST https://api.perplexity.ai/chat/completions \
        -H "Authorization: Bearer $PERPLEXITY_KEY" \
        -H "Content-Type: application/json" \
        -d "$(${pkgs.jq}/bin/jq -cn \
          --arg q "$query" \
          '{
            model: "llama-3.1-sonar-large-128k-online",
            messages: [{ role: "user", content: ($q + " — Focus on 2026 best practices for Nix flakes") }]
          }')" 2>/dev/null) || RESPONSE=''

      if [ -n "$RESPONSE" ]; then
        CONTENT=$(echo "$RESPONSE" | ${pkgs.jq}/bin/jq -r '.choices[0].message.content // ""')
      else
        CONTENT="[WARN] Perplexity API call failed or returned empty response."
      fi
    else
      CONTENT="[INFO] PERPLEXITY_KEY not set — skipping live research for: $query"
      echo "[research] WARN: PERPLEXITY_KEY not set, skipping API call" >&2
    fi

    RESULTS=$(echo "$RESULTS" | ${pkgs.jq}/bin/jq \
      --arg q "$query" \
      --arg c "$CONTENT" \
      '. + [{ query: $q, content: $c }]')
  done

  # ── Write output ───────────────────────────────────────────────────────────
  echo "$RESULTS" | ${pkgs.jq}/bin/jq '{ results: . }' > "$OUTPUT_FILE"
  echo "[research] Results written to $OUTPUT_FILE" >&2
''
