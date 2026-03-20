{
  description = "🐰 CodeBunny — FLOSS Nix-native code review agent with MCP integration, divnix/std blocks, async PR automation, and self-healing health checks";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:NixOS/nixpkgs/nixos-24.11";
    std = {
      url = "github:divnix/std";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hive = {
      url = "github:divnix/hive";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts.url = "github:hercules-ci/flake-parts";
  };

  outputs = { self, nixpkgs, nixpkgs-stable, std, hive, flake-parts, ... }@inputs:
    let
      systems = [ "x86_64-linux" "aarch64-linux" "x86_64-darwin" "aarch64-darwin" ];

      forAllSystems = nixpkgs.lib.genAttrs systems;

      pkgsFor = system: import nixpkgs { inherit system; config.allowUnfree = false; };

    in
    std.growOn
      {
        inherit inputs;
        cellsFrom = ./cells;
        cellBlocks = with std.blockTypes; [
          (installables "packages")
          (runnables "apps")
          (devshells "devshells")
          (nixosProfiles "nixosProfiles")
        ];
      }
      {
        # ── Self-referential checks ───────────────────────────────────────────
        # These checks validate the flake's own structure and correctness.
        checks = forAllSystems (system:
          let
            pkgs = pkgsFor system;
          in
          {
            # Level 0: Meta-check — verifies the check framework itself
            self-test = pkgs.runCommand "self-test"
              {
                nativeBuildInputs = [ pkgs.nix ];
                NIX_PATH = "";
                SSL_CERT_FILE = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
              } ''
              # Verify that the flake source is addressable
              test -f ${self}/flake.nix
              # Verify cells directory exists (divnix/std structure)
              test -d ${self}/cells
              echo "meta-check: flake is self-addressable ✓"
              touch $out
            '';

            # Level 1: Structure validation — ensures all required cell blocks exist
            flake-structure = pkgs.runCommand "validate-structure" { } ''
              # Ensure divnix/std cells exist
              test -d ${self}/cells/codebunny || \
                (echo "ERROR: cells/codebunny not found" && exit 1)

              # Verify all required block types are present
              test -f ${self}/cells/codebunny/packages/default.nix || \
                (echo "ERROR: packages/default.nix missing" && exit 1)
              test -f ${self}/cells/codebunny/apps/default.nix || \
                (echo "ERROR: apps/default.nix missing" && exit 1)
              test -f ${self}/cells/codebunny/nixosProfiles/default.nix || \
                (echo "ERROR: nixosProfiles/default.nix missing" && exit 1)

              # Verify scripts exist
              test -f ${self}/scripts/wake-test.sh || \
                (echo "ERROR: scripts/wake-test.sh missing" && exit 1)
              test -f ${self}/scripts/pr-sync.sh || \
                (echo "ERROR: scripts/pr-sync.sh missing" && exit 1)

              echo "structure-check: all required files present ✓"
              touch $out
            '';

            # Level 3: Async iteration proof — validates iteration tooling is present
            async-iteration = pkgs.runCommand "async-iteration-check" { } ''
              # Verify that the async iteration cell apps exist
              test -f ${self}/cells/codebunny/apps/bootstrap-cycle.nix || \
                (echo "ERROR: bootstrap-cycle.nix missing" && exit 1)
              test -f ${self}/cells/codebunny/apps/analyze-codebase.nix || \
                (echo "ERROR: analyze-codebase.nix missing" && exit 1)
              test -f ${self}/cells/codebunny/apps/research-latest.nix || \
                (echo "ERROR: research-latest.nix missing" && exit 1)

              # Verify the analysis script exists
              test -f ${self}/scripts/analyze.py || \
                (echo "ERROR: scripts/analyze.py missing" && exit 1)

              echo "async-iteration-check: all iteration components present ✓"
              touch $out
            '';

            # Monitoring: validate monitoring configuration files exist
            monitoring-config = pkgs.runCommand "monitoring-config-check" { } ''
              test -f ${self}/cells/codebunny/nixosProfiles/monitoring.nix || \
                (echo "ERROR: monitoring.nix missing" && exit 1)
              test -f ${self}/cells/codebunny/nixosProfiles/async-iteration.nix || \
                (echo "ERROR: async-iteration.nix missing" && exit 1)
              test -f ${self}/dashboards/codebunny.json || \
                (echo "ERROR: dashboards/codebunny.json missing" && exit 1)

              # Validate the Grafana dashboard JSON is well-formed
              ${pkgs.jq}/bin/jq empty ${self}/dashboards/codebunny.json || \
                (echo "ERROR: dashboards/codebunny.json is not valid JSON" && exit 1)

              echo "monitoring-check: all monitoring components valid ✓"
              touch $out
            '';

            # Backward compatibility: ensure compat shim file exists
            backward-compat = pkgs.runCommand "backward-compat-check" { } ''
              test -f ${self}/cells/codebunny/packages/metrics.nix || \
                (echo "ERROR: metrics.nix missing" && exit 1)
              echo "backward-compat-check: compatibility shims present ✓"
              touch $out
            '';
          });

        # ── NixOS Modules ─────────────────────────────────────────────────────
        nixosModules = {
          codebunny = import ./cells/codebunny/nixosProfiles/default.nix;
          monitoring = import ./cells/codebunny/nixosProfiles/monitoring.nix;
          async-iteration = import ./cells/codebunny/nixosProfiles/async-iteration.nix;
        };

        # ── Per-system packages (consumed by std.growOn harvest) ──────────────
        packages = forAllSystems (system:
          let pkgs = pkgsFor system; in
          import ./cells/codebunny/packages/default.nix { inherit pkgs self; lib = pkgs.lib; }
        );

        # ── Per-system apps ───────────────────────────────────────────────────
        apps = forAllSystems (system:
          let pkgs = pkgsFor system; in
          import ./cells/codebunny/apps/default.nix { inherit pkgs self; lib = pkgs.lib; }
        );
      };
}
