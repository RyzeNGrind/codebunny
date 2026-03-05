#!/usr/bin/env bash
# scripts/pr-sync.sh
#
# Scans related repositories for open PRs that mention divnix/std, framework,
# or consolidation topics and optionally auto-merges those that pass all checks.
#
# Usage:
#   scripts/pr-sync.sh [--auto-merge] [--repo REPO] ...
#
# Requires: gh (GitHub CLI), jq

set -euo pipefail

# ── Configuration ──────────────────────────────────────────────────────────
OWNER="${CODEBUNNY_GH_OWNER:-RyzeNGrind}"
AUTO_MERGE=0
REPOS=("nix-cfg" "stdenv" "deebo-prototype")
FILTER_PATTERN="(divnix|std|framework|consolidation|codebunny)"

# ── Argument parsing ────────────────────────────────────────────────────────
while [ $# -gt 0 ]; do
  case "$1" in
    --auto-merge)
      AUTO_MERGE=1
      ;;
    --repo)
      shift
      REPOS+=("$1")
      ;;
    --owner)
      shift
      OWNER="$1"
      ;;
    --filter)
      shift
      FILTER_PATTERN="$1"
      ;;
    -h|--help)
      echo "Usage: $0 [--auto-merge] [--repo REPO] [--owner OWNER] [--filter PATTERN]"
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      exit 1
      ;;
  esac
  shift
done

# ── Dependency checks ───────────────────────────────────────────────────────
for cmd in gh jq; do
  if ! command -v "$cmd" > /dev/null 2>&1; then
    echo "ERROR: '$cmd' is required but not found in PATH" >&2
    exit 1
  fi
done

# ── Scan each repository ────────────────────────────────────────────────────
found_any=0

for repo in "${REPOS[@]}"; do
  full_repo="$OWNER/$repo"
  echo "── Scanning $full_repo ──────────────────────────────────"

  # Fetch open PRs (returns [] if repo doesn't exist / no access)
  prs=$(gh pr list \
    --repo "$full_repo" \
    --state open \
    --json number,title,headRefName,statusCheckRollup \
    2>/dev/null || echo "[]")

  if [ "$prs" = "[]" ] || [ -z "$prs" ]; then
    echo "  No open PRs found (or repo not accessible)."
    continue
  fi

  # Filter by topic pattern
  matching=$(echo "$prs" | jq \
    --arg pat "$FILTER_PATTERN" \
    '[.[] | select(.title | test($pat; "i"))]')

  count=$(echo "$matching" | jq 'length')
  if [ "$count" -eq 0 ]; then
    echo "  No matching PRs."
    continue
  fi

  found_any=1
  echo "  Found $count matching PR(s):"

  echo "$matching" | jq -r '.[] | "  #\(.number) \(.title)"'

  if [ "$AUTO_MERGE" -eq 1 ]; then
    while IFS= read -r pr_number; do
      # Only auto-merge if all checks pass
      all_pass=$(echo "$matching" | jq \
        --argjson n "$pr_number" \
        '[.[] | select(.number == $n) | .statusCheckRollup // [] | .[].state] | all(. == "SUCCESS")')

      if [ "$all_pass" = "true" ]; then
        echo "  Merging #$pr_number (all checks pass)..."
        gh pr merge "$pr_number" \
          --repo "$full_repo" \
          --auto \
          --squash \
          --delete-branch \
          2>/dev/null || echo "  WARN: merge failed for #$pr_number (non-fatal)"
      else
        echo "  Skipping #$pr_number (checks not all passing)."
      fi
    done < <(echo "$matching" | jq -r '.[].number')
  fi
done

if [ "$found_any" -eq 0 ]; then
  echo "No related PRs found across scanned repositories."
fi

echo "pr-sync complete."
