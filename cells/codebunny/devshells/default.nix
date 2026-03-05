# cells/codebunny/devshells/default.nix
#
# Development shell with all tools needed to work on CodeBunny.
{ pkgs, lib, self }:

{
  default = pkgs.mkShell {
    name = "codebunny-dev";

    packages = [
      # Nix tooling
      pkgs.nixpkgs-fmt
      pkgs.nil               # Nix language server
      pkgs.nix-tree          # Explore derivation closures

      # Code analysis
      pkgs.tree-sitter
      pkgs.semgrep

      # Scripting / data wrangling
      pkgs.jq
      pkgs.python3
      pkgs.curl

      # GitHub / Git workflow
      pkgs.gh
      pkgs.git

      # Shell check
      pkgs.shellcheck
    ];

    shellHook = ''
      echo "🐰 CodeBunny dev shell loaded."
      echo "  nix run .#analyze-codebase      — analyse the codebase"
      echo "  nix run .#bootstrap-cycle --dry-run  — dry-run the iteration cycle"
      echo "  nix run .#codebunny-metrics      — collect runtime metrics"
      echo "  bash scripts/wake-test.sh        — full wake-test suite"
    '';
  };
}
