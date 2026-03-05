# cells/codebunny/nixosProfiles/plugin-marketplace.nix
# Team Plugin Marketplace NixOS profile.
# Provides a private, governed plugin registry for CodeBunny extensions
# including Nix-aware review rules and MCP protocol validators.
{ config, pkgs, lib, ... }:

with lib;

{
  services.codebunny.pluginMarketplace = {
    enable = true;

    # Team plugins
    plugins = [
      {
        name = "nix-aware-review";
        description = "Nix-specific code review rules";
        author = "ryzengrind";
        version = "1.0.0";

        rules = [
          {
            pattern = "*.nix";
            checks = [
              "divnix-std-compliance"
              "recursive-nix-patterns"
              "flake-structure-validation"
            ];
          }
        ];
      }

      {
        name = "mcp-protocol-validator";
        description = "Validate MCP server implementations";
        author = "ryzengrind";
        version = "1.0.0";
        rules = [
          {
            pattern = "**/mcp/**/*.{ts,js}";
            checks = [
              "mcp-spec-compliance"
              "oauth-security"
              "error-handling"
            ];
          }
        ];
      }
    ];

    # Admin governance controls
    governance = {
      approvalRequired = true;
      allowedPublishers = [ "ryzengrind" ];
      autoUpdate = true;
    };
  };
}
