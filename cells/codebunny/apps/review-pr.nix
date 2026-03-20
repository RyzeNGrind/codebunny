{ pkgs, config, ... }:

{
  # review-pr: nix run .#review-pr -- --repo=owner/name --pr=N [--dry-run]
  type = "app";
  program = "${pkgs.writeShellApplication {
    name = "review-pr";
    runtimeInputs = [ pkgs.curl pkgs.jq ];
    text = ''
      exec codebunny review-pr "$@"
    '';
  }}/bin/review-pr";
}
