# CodeBunny Integration Guide

## Adding to nix-cfg

### 1. Add flake input

```nix
# nix-cfg/flake.nix
inputs.codebunny = {
  url = "github:RyzeNGrind/codebunny";
  inputs.nixpkgs.follows = "nixpkgs";
};
```

### 2. Expose the package

```nix
# nix-cfg/cells/infra/packages/default.nix
{inputs, cell}: {
  codebunny = inputs.codebunny.packages.${system}.default;
}
```

### 3. Enable the service on a host

```nix
# nix-cfg/hosts/ws/configuration.nix
{inputs, ...}: {
  imports = [
    inputs.codebunny.nixosProfiles.x86_64-linux.codebunny.nixosProfiles.service
  ];

  services.codebunny = {
    enable = true;
    autoHeal = true;
    port = 8080;
    mcpServers = [ "deebo" "chuck-norris" ];

    llmRouter.providers = {
      groq = {
        apiKeyFile = config.sops.secrets."codebunny/groq_key".path;
        priority = 1;
      };
    };

    n8n = {
      enable = true;
      workflows = [
        inputs.codebunny + "/workflows/pr-monitor.json"
        inputs.codebunny + "/workflows/auto-review.json"
        inputs.codebunny + "/workflows/merge-guard.json"
      ];
    };
  };
}
```

### 4. Configure sops secrets

```yaml
# secrets/codebunny.yaml (encrypted with sops-nix)
codebunny:
  groq_key: ENC[AES256_GCM,...]
  cerebras_key: ENC[AES256_GCM,...]
  together_key: ENC[AES256_GCM,...]
  github_token: ENC[AES256_GCM,...]
  webhook_secret: ENC[AES256_GCM,...]
```

```nix
# In your host configuration
sops.secrets."codebunny/groq_key" = {
  sopsFile = ./secrets/codebunny.yaml;
  owner = "codebunny";
};
```

### 5. Deploy

```bash
# Initial deployment (nixos-anywhere)
nix run github:nix-community/nixos-anywhere -- \
  --flake .#codebunny-server \
  root@your-server-ip

# Updates (colmena)
colmena apply --on @codebunny
```

---

## GitHub Webhook Setup

1. Go to your repository → Settings → Webhooks → Add webhook
2. Payload URL: `https://your-server/webhook/github`
3. Content type: `application/json`
4. Secret: (same as `CODEBUNNY_WEBHOOK_SECRET`)
5. Events: Pull requests

---

## n8n Import

1. Open n8n at `http://your-server:5678`
2. Go to Workflows → Import
3. Import each file from `workflows/`:
   - `pr-monitor.json`
   - `auto-review.json`
   - `merge-guard.json`
4. Activate all three workflows
5. Set credentials:
   - `GITHUB_TOKEN` environment variable on the n8n process

---

## Environment Variables

| Variable | Description | Required |
|----------|-------------|----------|
| `GITHUB_TOKEN` | GitHub PAT with `repo` + `pull_requests` scope | Yes |
| `CODEBUNNY_WEBHOOK_SECRET` | GitHub webhook secret | Yes |
| `GROQ_KEY` | Groq API key | Recommended |
| `CEREBRAS_KEY` | Cerebras API key | Optional |
| `TOGETHER_KEY` | Together.ai API key | Optional |
| `DEEBO_URL` | deebo MCP server URL | Optional |
| `CHUCK_NORRIS_URL` | chuck-norris MCP server URL | Optional |
| `CODEBUNNY_PORT` | HTTP server port (default: 8080) | No |
| `CODEBUNNY_URL` | Server URL for health checks | No |
| `RUST_LOG` | Log level (default: info) | No |

---

## Colmena Configuration

```nix
# colmena.nix
{
  meta = {
    nixpkgs = import <nixpkgs> {};
  };

  codebunny = { name, nodes, pkgs, ... }: {
    deployment = {
      targetHost = "codebunny.your-domain.com";
      targetUser = "root";
      tags = [ "codebunny" ];
    };

    imports = [ ./hosts/codebunny/configuration.nix ];
  };
}
```
