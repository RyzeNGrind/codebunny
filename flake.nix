{
  description = "🐰 CodeBunny — FLOSS Nix-native code review agent";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    std = {
      url = "github:divnix/std";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    hive = {
      url = "github:divnix/hive";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.std.follows = "std";
    };

    nix-fast-build = {
      url = "github:Mic92/nix-fast-build";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    crane = {
      url = "github:ipetkov/crane";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { std, hive, self, nixpkgs, rust-overlay, crane, nix-fast-build, ... }@inputs:
    std.growOn
      {
        inherit inputs;
        cellsFrom = ./cells;
        cellBlocks = with std.blockTypes; [
          (installables "packages")
          (runnables "apps")
          (devshells "devshells")
          (nixosProfiles "nixosProfiles")
          (nixosConfigurations "nixosConfigurations")
        ];
      }
      (hive.harvest self [
        [ "codebunny" "packages" ]
        [ "codebunny" "apps" ]
        [ "codebunny" "devshells" ]
        [ "codebunny" "nixosProfiles" ]
        [ "codebunny" "nixosConfigurations" ]
      ])
      {
        # Flake checks (nix-fast-build compatible)
        checks = builtins.listToAttrs (map (system: {
          name = system;
          value = import ./checks.nix {
            inherit system;
            pkgs = nixpkgs.legacyPackages.${system};
          };
        }) [ "x86_64-linux" "aarch64-linux" ]);

        # Default package (CLI)
        packages = builtins.listToAttrs (map (system: {
          name = system;
          value = rec {
            codebunny-cli = (import ./cells/codebunny/packages/cli.nix {
              pkgs = nixpkgs.legacyPackages.${system};
              inherit crane rust-overlay;
              src = self;
            });
            default = codebunny-cli;
          };
        }) [ "x86_64-linux" "aarch64-linux" ]);
      };
}
