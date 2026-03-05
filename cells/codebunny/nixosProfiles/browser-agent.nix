# cells/codebunny/nixosProfiles/browser-agent.nix
# Browser Agent NixOS profile.
# Enables Playwright-based browser control for UI testing workflows:
# visual regression, console error detection, and network failure capture.
{ config, pkgs, lib, ... }:

with lib;

{
  services.codebunny.browserAgent = {
    enable = true;

    # Playwright for browser automation
    browser = {
      engine = "playwright";
      browsers = [ "chromium" "firefox" ];
    };

    # UI testing workflows
    workflows = [
      {
        name = "visual-regression";
        steps = [
          "Navigate to PR preview URL"
          "Capture screenshots"
          "Compare with baseline"
          "Report differences in review"
        ];
      }

      {
        name = "console-error-detection";
        steps = [
          "Open developer console"
          "Monitor for errors"
          "Capture network failures"
          "Include in review comments"
        ];
      }
    ];
  };

  # Playwright system dependencies
  environment.systemPackages = with pkgs; [
    playwright-driver.browsers
  ];
}
