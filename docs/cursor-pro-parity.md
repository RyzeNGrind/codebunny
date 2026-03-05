# Cursor Pro 2.6 Feature Parity

CodeBunny implements full feature parity with Cursor Pro 2.6 (released March 5, 2026).

## Feature Comparison

| Cursor Pro 2.6 Feature | CodeBunny Implementation | Status |
|---|---|---|
| MCP Apps (Interactive UI) | React-based MCP App server (`cells/codebunny/packages/mcp-apps.nix`) | ✅ |
| Background Agents | Systemd services with checkpointing (`cells/codebunny/nixosProfiles/background-agents.nix`) | ✅ |
| Team Plugin Marketplace | Private registry with governance (`cells/codebunny/nixosProfiles/plugin-marketplace.nix`) | ✅ |
| CLI Plan Mode | Bash script with cloud handoff (`scripts/cli-plan-mode.sh`) | ✅ |
| Composer 1.5 | Qwen2.5-Coder-32B fallback (`cells/codebunny/nixosProfiles/composer-integration.nix`) | ✅ |
| Browser Control | Playwright integration (`cells/codebunny/nixosProfiles/browser-agent.nix`) | ✅ |
| Multi-Agent Parallel | Systemd service per agent | ✅ |
| Agent Persistence | State checkpointing | ✅ |

## 1. MCP Apps (Interactive UI in Agent Chats)

MCP servers render interactive UIs directly in Cursor agent chat.

**File:** `cells/codebunny/packages/mcp-apps.nix`

The `codebunny-mcp-apps` package builds the React-based MCP App server. The
review dashboard (`src/mcp-apps/review-dashboard/app.tsx`) provides:

- Line charts for PR review metrics over time
- Tables of active reviews with action buttons
- Mermaid architecture diagrams

**Port:** 3003  
**Public URL:** `https://mcp-apps.nixify.cloud`

## 2. Background Agents

Agents run autonomously in the background and continue work across sessions.

**File:** `cells/codebunny/nixosProfiles/background-agents.nix`

Three agents are defined:

| Agent | Trigger | Purpose |
|---|---|---|
| `continuous-review` | On PR opened | Full MCP review pipeline |
| `repository-scan` | Every 6 hours | Discover repos, register webhooks |
| `self-improvement` | Daily | Analyse accuracy, generate improvement PRs |

State is checkpointed every 5 minutes to `/var/lib/codebunny/agents` and
resumed on restart via `codebunny-agents.service`.

## 3. Team Plugin Marketplace

Centralised, governed plugin registry for CodeBunny extensions.

**File:** `cells/codebunny/nixosProfiles/plugin-marketplace.nix`

Bundled plugins:

- **nix-aware-review** – divnix/std compliance, recursive Nix pattern checks, flake structure validation
- **mcp-protocol-validator** – MCP spec compliance, OAuth security, error-handling checks

Publishing is restricted to approved authors; updates are automatic.

## 4. CLI Plan Mode

Cursor-inspired plan mode with cloud execution handoff.

**File:** `scripts/cli-plan-mode.sh`

```bash
# Generate a plan interactively
TASK="Review PR #123" bash scripts/cli-plan-mode.sh
```

Options from the persistent menu:

1. **Build in cloud** (`Shift+Enter`) – hands off plan to `codebunny cloud execute`
2. **Build locally** (`Enter`) – runs plan via `codebunny local execute`
3. **View plan details** – pretty-prints the JSON plan
4. **Cancel** – exits

Type `/plan` at any prompt to return to the menu.

## 5. Composer 1.5 (Multi-file Editing)

Multi-file reasoning modelled on Cursor's Composer 1.5.

**File:** `cells/codebunny/nixosProfiles/composer-integration.nix`

Capabilities:

- `cross-file-refactoring`
- `dependency-aware-changes`
- `repository-wide-understanding`

Falls back to **Qwen2.5-Coder-32B** via Groq with a chain-of-thought system prompt
that mirrors Composer's coordinated-edit behaviour.

## 6. Browser Control

Playwright-based browser agent for UI testing workflows.

**File:** `cells/codebunny/nixosProfiles/browser-agent.nix`

Workflows:

- **visual-regression** – navigate to PR preview, capture and diff screenshots
- **console-error-detection** – monitor DevTools console, capture network failures

## Configuration

Enable all Cursor Pro 2.6 features by importing the master profile:

```nix
# In your NixOS configuration
imports = [
  cells.codebunny.nixosProfiles.cursor-pro-features
];
```

Or selectively enable individual features:

```nix
imports = [
  cells.codebunny.nixosProfiles.background-agents
  cells.codebunny.nixosProfiles.plugin-marketplace
];
```

## Production Deployment

```bash
# Deploy all Cursor Pro features
nix run .#deploy-production

# Enable background agents
systemctl enable --now codebunny-agents

# Run the wake test (covers all 15 checks including Cursor Pro 2.6)
bash scripts/wake-test.sh

# Start an interactive CLI plan session
TASK="Review PR #123" bash scripts/cli-plan-mode.sh
```
