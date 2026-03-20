{ pkgs, config, ... }:

{
  # deploy: nix run .#deploy -- [staging|production]
  type = "app";
  program = "${pkgs.writeShellApplication {
    name = "deploy";
    runtimeInputs = [ pkgs.colmena or pkgs.nixos-anywhere or pkgs.nix ];
    text = ''
      set -euo pipefail

      TARGET="''${1:-staging}"

      echo "🚀 Deploying CodeBunny to: $TARGET"

      case "$TARGET" in
        staging)
          echo "  Deploying to staging via colmena..."
          colmena apply --on @staging
          ;;
        production)
          echo "  Deploying to production via colmena..."
          colmena apply --on @production
          ;;
        *)
          echo "  ❌ Unknown target: $TARGET"
          echo "  Usage: nix run .#deploy -- [staging|production]"
          exit 1
          ;;
      esac

      echo "✅ Deployment complete"
    '';
  }}/bin/deploy";
}
