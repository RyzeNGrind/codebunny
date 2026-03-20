# CodeBunny service NixOS profile
# Configures the full MCP server stack and CodeRabbit review pipeline
{ config, pkgs, lib, ... }:

with lib;

{
  services.codebunny = {
    enable = true;

    # MCP server stack
    mcpServers = [
      # Debugging assistant
      {
        name = "deebo";
        url = "github:RyzeNGrind/deebo-prototype";
      }
      # Type-safety checker
      {
        name = "chuck-norris";
        url = "github:RyzeNGrind/chuck-norris";
      }
      # CodeRabbit MCP for enriched review context
      {
        name = "coderabbit";
        package = pkgs.coderabbit-mcp;
        port = 3001;

        # GitHub authentication for CodeRabbit MCP.
        # These values are intentionally kept as literal shell variable
        # references (escaped) so they are resolved at runtime from the
        # service's environment, not at Nix evaluation time.
        env = {
          GITHUB_TOKEN = "\${GITHUB_TOKEN}";
          GITHUB_PERMISSIONS = "repo,read:org";
        };

        # SSE transport
        transport = "sse";
        endpoint = "/sse";
      }
      # GitHub MCP for direct API access
      {
        name = "github";
        package = pkgs.github-mcp-server;
        port = 3002;
      }
    ];

    # CodeRabbit integration configuration
    coderabbit = {
      enable = true;

      # Use MCP for additional review context
      mcpContext = {
        slack = true;   # Read #dev channel guidelines
        linear = true;  # Link to issue tracking
        jira = false;
      };

      # Path-specific review instructions
      pathInstructions = [
        {
          filePattern = "cells/**/*.nix";
          instruction = "Ensure divnix/std block type compliance. Verify imports resolve.";
        }
        {
          filePattern = "flake.nix";
          instruction = "Check for self-referential cycles. Validate all inputs are used.";
        }
        {
          filePattern = "**.rs";
          instruction = "Verify MCP protocol compliance. Check error handling.";
        }
      ];
    };

    # Review pipeline: CodeBunny → CodeRabbit MCP → deebo → chuck-norris
    reviewPipeline = [
      { stage = "analysis";    service = "codebunny"; }
      { stage = "context";     service = "coderabbit-mcp"; }
      { stage = "validation";  service = "deebo"; }
      { stage = "type-check";  service = "chuck-norris"; }
    ];
  };

  # Expose MCP servers via ngrok tunnel (dev / remote access)
  services.ngrok = {
    enable = true;
    tunnels = {
      coderabbit-mcp = {
        proto = "http";
        addr = 3001;
        subdomain = "codebunny-coderabbit";
      };
    };
  };
}
