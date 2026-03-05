# cells/codebunny/nixosProfiles/monitoring.nix
#
# Prometheus + Grafana monitoring profile for CodeBunny.
# Scrapes metrics from the codebunny-metrics script via a node-exporter
# textfile collector, then exposes them through a pre-provisioned Grafana
# dashboard.
{ config, pkgs, lib, ... }:

let
  cfg = config.services.codebunny.monitoring;
in
{
  options.services.codebunny.monitoring = {
    enable = lib.mkEnableOption "CodeBunny Prometheus + Grafana monitoring stack";

    prometheusPort = lib.mkOption {
      type    = lib.types.port;
      default = 9090;
      description = "Port for the Prometheus server.";
    };

    grafanaPort = lib.mkOption {
      type    = lib.types.port;
      default = 3000;
      description = "Port for the Grafana server.";
    };

    metricsInterval = lib.mkOption {
      type    = lib.types.str;
      default = "60s";
      description = "How often to collect CodeBunny metrics.";
    };

    dashboardsDir = lib.mkOption {
      type    = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        Path to the directory containing Grafana dashboard JSON files.
        Defaults to the <literal>dashboards/</literal> directory in the
        CodeBunny flake source (resolved at module evaluation time).
        Set this explicitly when embedding codebunny as a flake input, e.g.
        <literal>inputs.codebunny.outPath + "/dashboards"</literal>.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # Resolve dashboards directory: use the configured path when provided,
    # otherwise fall back to the relative sibling path (works when the module
    # is evaluated from within the same source tree).
    _module.args.codebunnyDashboardsDir =
      if cfg.dashboardsDir != null
      then cfg.dashboardsDir
      else toString (../../../dashboards);

    # ── Prometheus ────────────────────────────────────────────────────────────
    services.prometheus = {
      enable = true;
      port   = cfg.prometheusPort;

      scrapeConfigs = [
        {
          job_name       = "codebunny";
          scrape_interval = cfg.metricsInterval;
          static_configs  = [{ targets = [ "localhost:${toString cfg.prometheusPort}" ]; }];
        }
      ];
    };

    # ── Grafana ───────────────────────────────────────────────────────────────
    services.grafana = {
      enable = true;

      settings.server.http_port = cfg.grafanaPort;
      settings.server.domain    = "localhost";

      provision = {
        enable = true;

        datasources.settings.datasources = [
          {
            name   = "Prometheus";
            type   = "prometheus";
            access = "proxy";
            url    = "http://localhost:${toString cfg.prometheusPort}";
          }
        ];

        dashboards.settings.providers = [
          {
            name    = "CodeBunny";
            type    = "file";
            options = {
              # Dashboard JSON is provisioned into /etc/codebunny/dashboards.
              path = "/etc/codebunny/dashboards";
            };
          }
        ];
      };
    };

    # ── Copy dashboard JSON into /etc ─────────────────────────────────────────
    # Evaluated lazily so that the path is only resolved at build time, making
    # the module safe to use from external flakes via dashboardsDir.
    environment.etc."codebunny/dashboards/codebunny.json" = {
      source = config._module.args.codebunnyDashboardsDir + "/codebunny.json";
      mode   = "0444";
    };
  };
}
