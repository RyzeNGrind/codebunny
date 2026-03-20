#!/usr/bin/env python3
"""
scripts/analyze.py

Analyses the codebase metrics collected by `nix run .#analyze-codebase` and
produces a structured JSON report of improvement opportunities.

Input JSON schema (from `nix eval .#codeMetrics --json`):
  { "nix_outputs": ["checks", "packages", ...] }

Output JSON schema:
  {
    "timestamp": "2026-03-05T12:00:00Z",
    "summary":   "Brief narrative of findings",
    "score":     0-100,
    "suggestions": [
      {
        "id":          "unique-id",
        "severity":    "high|medium|low",
        "category":    "structure|performance|security|quality",
        "title":       "Short title",
        "description": "Detailed description",
        "file":        "path/to/file or null"
      }
    ]
  }
"""

import argparse
import json
import sys
from datetime import datetime, timezone


# ── Required flake outputs ────────────────────────────────────────────────────
REQUIRED_OUTPUTS = [
    "checks",
    "packages",
    "apps",
    "nixosModules",
]

# ── Required cell files ───────────────────────────────────────────────────────
REQUIRED_CELLS = [
    "cells/codebunny/packages/default.nix",
    "cells/codebunny/packages/metrics.nix",
    "cells/codebunny/apps/default.nix",
    "cells/codebunny/apps/analyze-codebase.nix",
    "cells/codebunny/apps/bootstrap-cycle.nix",
    "cells/codebunny/apps/research-latest.nix",
    "cells/codebunny/nixosProfiles/default.nix",
    "cells/codebunny/nixosProfiles/monitoring.nix",
    "cells/codebunny/nixosProfiles/async-iteration.nix",
]

# ── Required scripts ──────────────────────────────────────────────────────────
REQUIRED_SCRIPTS = [
    "scripts/wake-test.sh",
    "scripts/pr-sync.sh",
    "scripts/analyze.py",
]


def analyse(metrics: dict) -> dict:
    """Produce the improvement report from collected metrics."""
    suggestions = []
    nix_outputs = set(metrics.get("nix_outputs", []))

    # Check for missing required flake outputs
    for output in REQUIRED_OUTPUTS:
        if output not in nix_outputs:
            suggestions.append({
                "id":          f"missing-output-{output}",
                "severity":    "high",
                "category":    "structure",
                "title":       f"Missing required flake output: {output}",
                "description": (
                    f"The flake is missing the '{output}' output, which is required "
                    "for divnix/std compatibility and the self-referential check suite."
                ),
                "file":        "flake.nix",
            })

    # Opportunistic: warn when running outside a Nix build
    if not nix_outputs:
        suggestions.append({
            "id":          "empty-outputs",
            "severity":    "medium",
            "category":    "quality",
            "title":       "No flake outputs detected",
            "description": (
                "The metrics file contains no nix_outputs.  This usually means the "
                "analysis ran outside of a full `nix eval` context.  Ensure "
                "`nix run .#analyze-codebase` is executed from within the flake root."
            ),
            "file":        None,
        })

    score = max(0, 100 - len(suggestions) * 15)

    return {
        "timestamp":   datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "summary":     (
            "No actionable improvements found — codebase is healthy." if not suggestions
            else f"{len(suggestions)} improvement(s) identified."
        ),
        "score":       score,
        "suggestions": suggestions,
    }


def main() -> None:
    parser = argparse.ArgumentParser(description="CodeBunny codebase analyser")
    parser.add_argument("--input",  required=True, help="Path to input metrics JSON")
    parser.add_argument("--output", required=True, help="Path for output improvements JSON")
    args = parser.parse_args()

    try:
        with open(args.input, "r", encoding="utf-8") as fh:
            metrics = json.load(fh)
    except (FileNotFoundError, json.JSONDecodeError) as exc:
        print(f"ERROR: could not read input file '{args.input}': {exc}", file=sys.stderr)
        sys.exit(1)

    report = analyse(metrics)

    with open(args.output, "w", encoding="utf-8") as fh:
        json.dump(report, fh, indent=2)

    print(f"[analyze] Score: {report['score']}/100 — {report['summary']}", file=sys.stderr)


if __name__ == "__main__":
    main()
