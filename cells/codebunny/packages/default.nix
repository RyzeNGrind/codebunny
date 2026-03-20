# cells/codebunny/packages/default.nix
#
# Aggregates all CodeBunny packages and re-exports them as a flat attrset so
# they are discoverable by both divnix/std harvest and the top-level flake.nix.
{ pkgs, lib, self }:

let
  metrics = import ./metrics.nix { inherit pkgs lib self; };
in
{
  # Metrics collection binary
  codebunny-metrics = metrics.codebunny-metrics;
}
