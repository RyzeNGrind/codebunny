{ inputs, cell }:

{ config, pkgs, lib, ... }:

{
  imports = [ cell.nixosProfiles.service ];

  system.stateVersion = "24.05";

  boot.loader.grub.device = "/dev/sda";

  networking = {
    hostName = "codebunny-server";
    useDHCP = true;
  };

  services.codebunny = {
    enable = true;
    package = cell.packages.codebunny-server;
    port = 8080;
    autoHeal = true;
    mcpServers = [ "deebo" "chuck-norris" ];

    llmRouter.providers = {
      groq = {
        apiKeyFile = config.sops.secrets."codebunny/groq_key".path;
        priority = 1;
      };
      cerebras = {
        apiKeyFile = config.sops.secrets."codebunny/cerebras_key".path;
        priority = 2;
      };
      together = {
        apiKeyFile = config.sops.secrets."codebunny/together_key".path;
        priority = 3;
      };
    };

    n8n = {
      enable = true;
      workflows = [
        ../../../workflows/pr-monitor.json
        ../../../workflows/auto-review.json
        ../../../workflows/merge-guard.json
      ];
    };
  };

  # sops-nix secrets management
  sops = {
    defaultSopsFile = ./secrets.yaml;
    secrets = {
      "codebunny/groq_key" = { owner = "codebunny"; };
      "codebunny/cerebras_key" = { owner = "codebunny"; };
      "codebunny/together_key" = { owner = "codebunny"; };
      "codebunny/github_token" = { owner = "codebunny"; };
      "codebunny/webhook_secret" = { owner = "codebunny"; };
    };
  };

  environment.systemPackages = with pkgs; [
    curl
    jq
    git
  ];
}
