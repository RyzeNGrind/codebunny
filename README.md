# 🐰 CodeBunny

> FLOSS Nix-native code review agent — Apache 2.0 | CodeRabbit feature-parity

[![CI](https://github.com/RyzeNGrind/codebunny/actions/workflows/ci.yml/badge.svg)](https://github.com/RyzeNGrind/codebunny/actions/workflows/ci.yml)

---

## Architecture

```
                      ┌─────────────────────────────────────────────┐
                      │            CodeBunny Platform                │
                      │                                              │
  GitHub Webhook ────►│  codebunny-server (Axum / port 8080)        │
                      │    ├── POST /webhook/github                  │
                      │    ├── POST /review                          │
                      │    ├── GET  /health                          │
                      │    └── GET  /mcp/:server/status              │
                      │                │                             │
                      │    ┌───────────▼───────────┐                │
                      │    │    Review Engine       │                │
                      │    │  ┌──────┐  ┌────────┐ │                │
                      │    │  │ MCP  │  │  LLM   │ │                │
                      │    │  │Bridge│  │ Router │ │                │
                      │    │  └──┬───┘  └───┬────┘ │                │
                      │    └─────│──────────│──────┘                │
                      │          │          │                        │
                      │    ┌─────▼──┐  ┌───▼──────────────────┐    │
                      │    │ deebo  │  │ groq → cerebras →    │    │
                      │    │ chuck- │  │ together (failover)   │    │
                      │    │ norris │  └──────────────────────┘    │
                      │    └────────┘                               │
                      │                                              │
                      │  n8n Workflows                               │
                      │    ├── pr-monitor    (webhook trigger)       │
                      │    ├── auto-review   (LLM routing)           │
                      │    └── merge-guard   (auto-merge gate)       │
                      └─────────────────────────────────────────────┘
```

## Quick Start

```bash
git clone https://github.com/RyzeNGrind/codebunny
cd codebunny

# Wake test (validates everything)
./scripts/wake-test.sh

# Manual PR review (dry run)
nix run .#review-pr -- --repo=owner/repo --pr=42 --dry-run

# Start server
GITHUB_TOKEN=ghp_... nix run github:RyzeNGrind/codebunny#codebunny-server

# Development shell
nix develop
```

## Cell Structure (divnix/std)

```
cells/codebunny/
├── packages/
│   ├── cli.nix          # Rust CLI (codebunny binary)
│   ├── server.nix       # Webhook server (codebunny-server)
│   └── agent.nix        # Background worker (codebunny-agent)
├── apps/
│   ├── review-pr.nix    # nix run .#review-pr
│   ├── health-check.nix # nix run .#health-check
│   └── deploy.nix       # nix run .#deploy -- [staging|production]
├── devshells/
│   └── default.nix      # Dev environment
├── nixosProfiles/
│   └── service.nix      # Systemd service + self-healing watchdog
└── nixosConfigurations/
    └── server.nix        # Full NixOS server config
```

## LLM Router

Task-aware routing with automatic failover:

| Task | Model | Provider Priority |
|------|-------|-------------------|
| Code Review | `qwen2.5-coder-32b-instruct` | groq → cerebras → together |
| Security | `granite-guardian-3.1-8b` | groq → cerebras → together |
| Documentation | `llama-3.3-70b-versatile` | groq → cerebras → together |

Configure via environment:

```bash
export GROQ_KEY=gsk_...
export CEREBRAS_KEY=csk_...
export TOGETHER_KEY=tok_...
```

## MCP Integration

- **deebo** — debugging analysis and root-cause hints
- **chuck-norris** — type-safety enforcement

```bash
export DEEBO_URL=http://localhost:9001
export CHUCK_NORRIS_URL=http://localhost:9002
```

## N8N Workflows

Import from `workflows/`:

| File | Trigger | Purpose |
|------|---------|---------|
| `pr-monitor.json` | GitHub webhook (PR opened/sync) | Filter + dispatch review |
| `auto-review.json` | HTTP POST | Route to LLM, update status |
| `merge-guard.json` | PR review submitted | Auto-merge on green + approved |

## Self-Healing

The systemd service restarts automatically on failure (up to 3 times in 120s). A health-check timer fires every 30 seconds and restarts the service if the `/health` endpoint stops responding.

```nix
services.codebunny = {
  enable = true;
  autoHeal = true;
  port = 8080;
  mcpServers = [ "deebo" "chuck-norris" ];
};
```

## CI

```yaml
jobs:
  test:
    runs-on: [self-hosted, ws]
    steps:
      - name: Nix Fast Build
        run: nix run github:Mic92/nix-fast-build -- --flake .#checks
```

## License

Apache 2.0 — see [LICENSE](LICENSE)
