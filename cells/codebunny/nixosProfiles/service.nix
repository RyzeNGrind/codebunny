{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.services.codebunny;
in
{
  options.services.codebunny = {
    enable = mkEnableOption "CodeBunny code review agent";

    package = mkOption {
      type = types.package;
      description = "The codebunny server package to use";
    };

    port = mkOption {
      type = types.port;
      default = 8080;
      description = "Port for the HTTP server";
    };

    dataDir = mkOption {
      type = types.path;
      default = "/var/lib/codebunny";
      description = "Directory for persistent data";
    };

    logLevel = mkOption {
      type = types.enum [ "error" "warn" "info" "debug" "trace" ];
      default = "info";
      description = "Log verbosity level";
    };

    autoHeal = mkOption {
      type = types.bool;
      default = true;
      description = "Enable automatic service restart on failure";
    };

    mcpServers = mkOption {
      type = types.listOf types.str;
      default = [ "deebo" "chuck-norris" ];
      description = "List of MCP server names to enable";
    };

    llmRouter = {
      providers = mkOption {
        type = types.attrsOf (types.submodule {
          options = {
            apiKeyFile = mkOption {
              type = types.path;
              description = "Path to sops-encrypted API key file";
            };
            priority = mkOption {
              type = types.int;
              default = 1;
            };
          };
        });
        default = { };
        description = "LLM provider configuration";
      };
    };

    n8n = {
      enable = mkOption {
        type = types.bool;
        default = false;
        description = "Enable n8n workflow integration";
      };
      workflows = mkOption {
        type = types.listOf types.path;
        default = [ ];
        description = "Paths to n8n workflow JSON files";
      };
    };
  };

  config = mkIf cfg.enable {
    users.users.codebunny = {
      isSystemUser = true;
      group = "codebunny";
      home = cfg.dataDir;
      createHome = true;
      description = "CodeBunny service user";
    };

    users.groups.codebunny = { };

    systemd.services.codebunny = {
      description = "CodeBunny Code Review Agent";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];

      environment = {
        RUST_LOG = cfg.logLevel;
        CODEBUNNY_PORT = toString cfg.port;
        CODEBUNNY_DATA_DIR = cfg.dataDir;
        CODEBUNNY_MCP_SERVERS = concatStringsSep "," cfg.mcpServers;
      };

      serviceConfig = {
        User = "codebunny";
        Group = "codebunny";
        ExecStart = "${cfg.package}/bin/codebunny-server";
        WorkingDirectory = cfg.dataDir;

        # Self-healing: restart on failure (health check timer handles watchdog logic)
        Restart = if cfg.autoHeal then "on-failure" else "no";
        RestartSec = "10s";
        StartLimitBurst = 3;
        StartLimitIntervalSec = "120s";

        # Hardening
        PrivateTmp = true;
        ProtectSystem = "strict";
        ProtectHome = true;
        NoNewPrivileges = true;
        ReadWritePaths = [ cfg.dataDir ];

        # Logging
        StandardOutput = "journal";
        StandardError = "journal";
        SyslogIdentifier = "codebunny";
      };
    };

    # Periodic health check timer
    systemd.services.codebunny-health = {
      description = "CodeBunny health check";
      after = [ "codebunny.service" ];

      serviceConfig = {
        Type = "oneshot";
        User = "codebunny";
        ExecStart = pkgs.writeShellScript "codebunny-health" ''
          set -euo pipefail
          result=$(curl -sf --max-time 5 http://localhost:${toString cfg.port}/health || echo '{"status":"error"}')
          status=$(echo "$result" | ${pkgs.jq}/bin/jq -r '.status // "error"')
          if [ "$status" != "ok" ]; then
            echo "Health check failed: $result" >&2
            systemctl restart codebunny.service
            exit 1
          fi
          echo "Health check OK"
        '';
      };
    };

    systemd.timers.codebunny-health = {
      description = "CodeBunny health check timer";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnBootSec = "60s";
        OnUnitActiveSec = "30s";
        Unit = "codebunny-health.service";
      };
    };

    networking.firewall.allowedTCPPorts = [ cfg.port ];
  };
}
