# cells/codebunny/nixosProfiles/composer-integration.nix
# Composer 1.5 integration NixOS profile.
# Enables multi-file reasoning and coordinated edits across the codebase,
# modelled after Cursor's Composer 1.5 in-house model with an open-source fallback.
{ config, pkgs, lib, ... }:

with lib;

{
  services.codebunny.composerMode = {
    enable = true;

    # Multi-file edit capabilities
    capabilities = [
      "cross-file-refactoring"
      "dependency-aware-changes"
      "repository-wide-understanding"
    ];

    # Fallback LLM for open-source alternative to Composer 1.5
    fallbackModel = {
      provider = "groq";
      model = "qwen2.5-coder-32b";

      # Simulate Composer behaviour with chain-of-thought
      systemPrompt = ''
        You are a multi-file code editor. When making changes:
        1. Understand the entire codebase context
        2. Identify all dependent files
        3. Make coordinated edits across files
        4. Validate changes maintain consistency
      '';
    };
  };
}
