# cells/codebunny/nixosProfiles/background-agents.nix
# Background Agents NixOS profile.
# Defines autonomous agent tasks that run in the background across sessions,
# including continuous PR review, repository scanning, and self-improvement.
{ config, pkgs, lib, ... }:

with lib;

{
  services.codebunny.backgroundAgents = {
    enable = true;

    # Define background agent tasks
    agents = [
      {
        name = "continuous-review";
        trigger = "on-pr-opened";
        task = ''
          1. Fetch PR diff
          2. Run all MCP servers in parallel
          3. Generate review comments
          4. Post to GitHub
          5. Update MCP App dashboard
        '';
        maxDuration = "15m";
        retries = 3;
      }

      {
        name = "repository-scan";
        trigger = "cron:0 */6 * * *"; # Every 6 hours
        task = ''
          1. Scan all repos for .codebunny.nix
          2. Auto-register webhooks
          3. Update MCP context
        '';
      }

      {
        name = "self-improvement";
        trigger = "cron:0 0 * * *"; # Daily
        task = ''
          1. Analyze review accuracy
          2. Research latest practices
          3. Generate improvement PRs
        '';
        mcpServers = [ "github" "coderabbit" ];
      }
    ];

    # Agent state persistence and checkpointing
    persistence = {
      stateDir = "/var/lib/codebunny/agents";
      checkpointInterval = "5m";
      resumeOnRestart = true;
    };
  };

  # Systemd service for background agents
  systemd.services.codebunny-agents = {
    description = "CodeBunny Background Agents";
    wantedBy = [ "multi-user.target" ];

    serviceConfig = {
      Type = "notify";
      ExecStart = "${pkgs.codebunny}/bin/codebunny-agent-runner";
      Restart = "always";

      # Agent checkpointing for session resume
      StateDirectory = "codebunny/agents";
      RuntimeDirectory = "codebunny";
    };
  };
}
