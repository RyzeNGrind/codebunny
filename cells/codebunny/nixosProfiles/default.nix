# cells/codebunny/nixosProfiles/default.nix
#
# Base NixOS profile for the CodeBunny service.  Import this from your
# system configuration to get the core systemd unit + health-check wiring.
{ config, pkgs, lib, ... }:

let
  cfg = config.services.codebunny;
in
{
  options.services.codebunny = {
    enable = lib.mkEnableOption "CodeBunny code-review agent";

    port = lib.mkOption {
      type    = lib.types.port;
      default = 8080;
      description = "Port for the CodeBunny webhook / API server.";
    };

    stateDir = lib.mkOption {
      type    = lib.types.str;
      default = "/var/lib/codebunny";
      description = "Directory used for persistent state and metrics files.";
    };

    extraEnvironment = lib.mkOption {
      type    = lib.types.attrsOf lib.types.str;
      default = { };
      description = "Additional environment variables for the service.";
    };

    migrations = {
      enable = lib.mkEnableOption "automatic configuration migrations";
      from   = lib.mkOption { type = lib.types.str; default = "v0"; };
      to     = lib.mkOption { type = lib.types.str; default = "v1"; };
    };

    compatibility = {
      strictMode = lib.mkOption {
        type    = lib.types.bool;
        default = false;
        description = "When false, fall back gracefully to older APIs.";
      };
      warnOnDeprecation = lib.mkOption {
        type    = lib.types.bool;
        default = true;
        description = "Emit warnings when deprecated configuration keys are used.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # ── State directory ──────────────────────────────────────────────────────
    systemd.tmpfiles.rules = [
      "d ${cfg.stateDir}         0750 codebunny codebunny -"
      "d ${cfg.stateDir}/metrics 0750 codebunny codebunny -"
    ];

    # ── System user ──────────────────────────────────────────────────────────
    users.users.codebunny = {
      isSystemUser = true;
      group        = "codebunny";
      home         = cfg.stateDir;
      description  = "CodeBunny service user";
    };
    users.groups.codebunny = { };

    # ── Systemd service ───────────────────────────────────────────────────────
    systemd.services.codebunny = {
      description = "CodeBunny code-review agent";
      wantedBy    = [ "multi-user.target" ];
      after       = [ "network.target" ];

      environment = {
        CODEBUNNY_PORT      = toString cfg.port;
        CODEBUNNY_STATE_DIR = cfg.stateDir;
      } // cfg.extraEnvironment;

      serviceConfig = {
        User             = "codebunny";
        Group            = "codebunny";
        WorkingDirectory = cfg.stateDir;
        # Health watchdog: the service must sd_notify WATCHDOG=1 every 30 s.
        WatchdogSec      = "30s";
        Restart          = "on-failure";
        RestartSec       = "10s";
        StartLimitBurst  = 3;
        StartLimitIntervalSec = "60s";
        # Minimal sandboxing
        PrivateTmp       = true;
        NoNewPrivileges  = true;
        # Placeholder ExecStart — override in a concrete configuration.
        ExecStart        = "${pkgs.bash}/bin/bash -c 'echo \"codebunny: no ExecStart configured\" >&2; sleep infinity'";
      };
    };
  };
}
