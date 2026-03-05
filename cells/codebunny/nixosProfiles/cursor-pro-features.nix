# cells/codebunny/nixosProfiles/cursor-pro-features.nix
# Cursor Pro 2.6 feature parity profile for CodeBunny.
# Assembles all Cursor Pro 2.6 features: MCP Apps, Background Agents,
# Plugin Marketplace, Composer mode, and Browser Agent.
{ config, pkgs, lib, ... }:

with lib;

{
  imports = [
    ./background-agents.nix
    ./plugin-marketplace.nix
    ./composer-integration.nix
    ./browser-agent.nix
  ];

  services.codebunny = {
    enable = true;

    # Cursor Pro 2.6 feature parity
    cursorFeatures = {
      mcpApps.enable = true;           # Interactive UI in agent chat
      backgroundAgents.enable = true;  # Async execution across sessions
      pluginMarketplace.enable = true; # Team-governed plugin registry
      composerMode.enable = true;      # Multi-file coordinated edits
      browserAgent.enable = true;      # Playwright UI testing
    };

    # MCP App server for interactive visualizations
    mcpAppServer = {
      port = 3003;
      apps = [
        pkgs.codebunny-mcp-apps
      ];
    };
  };

  # Nginx reverse proxy for MCP App hosting
  services.nginx.virtualHosts."mcp-apps.nixify.cloud" = {
    forceSSL = true;
    enableACME = true;
    locations."/" = {
      proxyPass = "http://localhost:3003";
      proxyWebsockets = true;
    };
  };
}
