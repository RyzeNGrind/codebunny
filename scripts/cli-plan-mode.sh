#!/usr/bin/env bash
# scripts/cli-plan-mode.sh
# Cursor-inspired plan mode for CodeBunny CLI.
# Generates an execution plan for review tasks and supports cloud or local execution
# with a persistent interactive menu and keyboard shortcuts.
#
# Usage:
#   bash scripts/cli-plan-mode.sh
#   TASK="Review PR #456" bash scripts/cli-plan-mode.sh

set -euo pipefail

TASK="${TASK:-Review PR}"

function plan_mode() {
  echo "🐰 CodeBunny CLI Plan Mode"
  echo "  Generating plan for: $TASK"
  echo ""

  # Generate execution plan
  PLAN=$(codebunny plan generate \
    --task "$TASK" \
    --mcp-servers deebo,chuck-norris,coderabbit \
    --output json 2>/dev/null || echo '{"task":"'"$TASK"'","steps":[],"status":"draft"}')

  # Show persistent decision menu
  while true; do
    echo ""
    echo "Plan generated. Choose action:"
    echo "  1. Build in cloud  [enter: build-cloud]"
    echo "  2. Build locally   [enter: build-local, or press Enter]"
    echo "  3. View plan details"
    echo "  4. Cancel"
    echo ""
    echo "  Type /plan to return to this menu"
    echo ""
    read -rp "> " choice

    case "$choice" in
      1|"build-cloud")
        echo "☁️  Handing off to cloud execution..."
        codebunny cloud execute --plan "$PLAN"
        break
        ;;
      2|"build-local"|"")
        echo "💻 Executing locally..."
        codebunny local execute --plan "$PLAN"
        break
        ;;
      3)
        echo "$PLAN" | python3 -m json.tool 2>/dev/null || echo "$PLAN"
        ;;
      4)
        echo "Cancelled."
        exit 0
        ;;
      "/plan")
        continue
        ;;
      *)
        echo "Unknown option: $choice"
        ;;
    esac
  done
}

plan_mode
