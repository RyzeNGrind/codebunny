# cells/codebunny/nixosProfiles/async-iteration.nix
#
# NixOS profile that runs the CodeBunny continuous-iteration daemon as a
# systemd service.  The daemon analyses the codebase every hour, and opens
# a GitHub issue whenever it finds improvement opportunities.
#
# NOTE: this module uses `self` (the flake self-reference) to locate built
# apps.  Pass it via `nixosSystem.specialArgs` or the hive `bee.pkgs` idiom:
#
#   nixosSystem {
#     specialArgs = { inherit self; };
#     modules     = [ codebunny.nixosModules.async-iteration ... ];
#   }
{ config, pkgs, lib, self ? null, ... }:

let
  cfg = config.services.codebunny.asyncIteration;

  # When `self` is available (passed via specialArgs), reference the built app
  # directly from the store.  Otherwise fall back to `nix run .#` which
  # requires `nix` to be present at runtime.
  analyzeCmd =
    if self != null
    then toString (import ../apps/analyze-codebase.nix { inherit pkgs lib self; })
    else "${pkgs.nix}/bin/nix run .#analyze-codebase --";

  iterateContinuously = pkgs.writeShellScript "codebunny-iterate" ''
    set -euo pipefail

    while true; do
      echo "[$(date -u +%Y-%m-%dT%H:%M:%SZ)] Starting iteration cycle..."

      # 1. Self-analyse
      ${analyzeCmd} \
        > /tmp/codebunny-analysis.json 2>/dev/null || {
        echo "WARN: analysis failed, skipping" >&2
        sleep 3600
        continue
      }

      # 2. Create improvement issue if suggestions exist
      SUGGESTION_COUNT=$(${pkgs.jq}/bin/jq '.suggestions | length' /tmp/codebunny-analysis.json)
      if [ "$SUGGESTION_COUNT" -gt 0 ]; then
        echo "Found $SUGGESTION_COUNT suggestion(s) — creating improvement issue..."
        ${pkgs.gh}/bin/gh api /repos/RyzeNGrind/codebunny/issues \
          -f title="chore: automated optimisation from self-analysis ($(date -u +%Y-%m-%d))" \
          -f body="$(cat /tmp/codebunny-analysis.json)" || \
          echo "WARN: failed to create improvement issue" >&2
      else
        echo "No suggestions found — codebase is healthy."
      fi

      sleep ${toString cfg.intervalSeconds}
    done
  '';
in
{
  options.services.codebunny.asyncIteration = {
    enable = lib.mkEnableOption "CodeBunny continuous async-iteration daemon";

    intervalSeconds = lib.mkOption {
      type    = lib.types.ints.positive;
      default = 3600;
      description = "Seconds to sleep between iteration cycles.";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.codebunny-iterate = {
      description = "CodeBunny Continuous Iteration";
      wantedBy    = [ "multi-user.target" ];
      after       = [ "network.target" ];

      serviceConfig = {
        Type       = "simple";
        ExecStart  = toString iterateContinuously;
        Restart    = "always";
        RestartSec = "60s";
        # Least-privilege
        DynamicUser    = true;
        PrivateTmp     = true;
        NoNewPrivileges = true;
      };
    };
  };
}
