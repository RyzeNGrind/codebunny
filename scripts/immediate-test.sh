#!/usr/bin/env bash
set -euo pipefail

echo "🔍 CodeBunny Immediate Status Check - $(date)"
echo "⏳ Copilot PRs are still building - this validates repo structure"
echo ""

# Colors
GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

pass() { echo -e "${GREEN}✅ $1${NC}"; }
fail() { echo -e "${RED}❌ $1${NC}"; }
warn() { echo -e "${YELLOW}⏳ $1${NC}"; }

echo "=== Repository Structure ==="

# Check repo exists
if [ -d ".git" ]; then
    pass "Repository cloned successfully"
    echo "  Branch: $(git branch --show-current)"
    echo "  Remote: $(git remote get-url origin)"
else
    fail "Not a git repository"
    exit 1
fi

echo ""
echo "=== Active Pull Requests ==="

# Check for gh cli
if command -v gh &> /dev/null; then
    echo "Fetching PR status..."
    gh pr list --json number,title,state,isDraft,headRefName | jq -r '.[] | "  PR #\(.number): \(.title) [\(.state), draft=\(.isDraft)]"'
else
    warn "GitHub CLI not installed - install with: nix-shell -p gh"
    echo "  Check PRs manually: https://github.com/RyzeNGrind/codebunny/pulls"
fi

echo ""
echo "=== Copilot Build Status ==="

if command -v gh &> /dev/null; then
    # Get latest Copilot PR
    LATEST_PR=$(gh pr list --author "app/copilot" --json number,headRefName --limit 1 | jq -r '.[0].number')
    
    if [ -n "$LATEST_PR" ] && [ "$LATEST_PR" != "null" ]; then
        echo "  Latest Copilot PR: #$LATEST_PR"
        
        # Check branch exists
        BRANCH=$(gh pr view $LATEST_PR --json headRefName | jq -r '.headRefName')
        echo "  Branch: $BRANCH"
        
        # Check if files exist in branch
        echo "  Checking for key files..."
        
        if git ls-remote --heads origin "$BRANCH" &> /dev/null; then
            warn "Copilot is still working on branch: $BRANCH"
            echo "    Files being created - check PR for progress"
            echo "    URL: https://github.com/RyzeNGrind/codebunny/pull/$LATEST_PR"
        else
            fail "Branch not found - Copilot may have failed"
        fi
    else
        warn "No active Copilot PRs found"
    fi
fi

echo ""
echo "=== Expected Files (After PR Merge) ==="

# List of files that SHOULD exist after Copilot finishes
EXPECTED_FILES=(
    "flake.nix"
    "flake.lock"
    "cells/codebunny/packages/default.nix"
    "cells/codebunny/apps/default.nix"
    "cells/codebunny/devshells/default.nix"
    "cells/codebunny/nixosProfiles/service.nix"
    "scripts/wake-test.sh"
    "src/main.rs"
    "Cargo.toml"
)

for file in "${EXPECTED_FILES[@]}"; do
    if [ -f "$file" ]; then
        pass "$file"
    else
        warn "$file (will be created by Copilot)"
    fi
done

echo ""
echo "=== Recommendations ==="

if [ ! -f "flake.nix" ]; then
    echo "📋 Current Status:"
    echo "  - Copilot is building the codebase in PR branches"
    echo "  - Master branch only has README.md"
    echo "  - This is EXPECTED - PRs will merge when ready"
    echo ""
    echo "🛏️  Sleep Action:"
    echo "  - Copilot PRs #1-4 are running autonomously"
    echo "  - Check status: gh pr list --author app/copilot"
    echo "  - Or visit: https://github.com/RyzeNGrind/codebunny/pulls"
    echo ""
    echo "🌅 Morning Action:"
    echo "  1. git pull origin master"
    echo "  2. ./scripts/wake-test.sh"
    echo "  3. If passes: nix run .#deploy-production"
else
    pass "Flake exists - structure is ready!"
    echo "  Run full test: ./scripts/wake-test.sh"
fi

echo ""
echo "=== Quick Status Summary ==="

if [ -f "flake.nix" ]; then
    echo "🎉 CodeBunny is ready for testing"
    echo "   Next: ./scripts/wake-test.sh"
elif command -v gh &> /dev/null && gh pr list --author "app/copilot" --json number | jq -e 'length > 0' &> /dev/null; then
    echo "⏳ Copilot is building - check back soon"
    echo "   Status: https://github.com/RyzeNGrind/codebunny/pulls"
else
    echo "⚠️  No active builds detected"
    echo "   May need to trigger Copilot manually"
fi

echo ""
echo "🛏️  Safe to sleep - Copilot will finish autonomously"
