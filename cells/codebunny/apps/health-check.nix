{ pkgs, config, ... }:

{
  # health-check: exit 0 = healthy, non-zero = unhealthy
  type = "app";
  program = "${pkgs.writeShellApplication {
    name = "health-check";
    runtimeInputs = [ pkgs.curl pkgs.jq ];
    text = ''
      set -euo pipefail

      BASE_URL="''${CODEBUNNY_URL:-http://localhost:8080}"

      echo "🔍 CodeBunny Health Check"

      # Check main health endpoint
      if curl -sf --max-time 5 "$BASE_URL/health" | jq -e '.status == "ok"' > /dev/null 2>&1; then
        echo "  ✅ HTTP server: OK"
      else
        echo "  ❌ HTTP server: FAILED (''${BASE_URL}/health)"
        exit 1
      fi

      # Check MCP deebo
      if curl -sf --max-time 5 "$BASE_URL/mcp/deebo/status" > /dev/null 2>&1; then
        echo "  ✅ MCP deebo: OK"
      else
        echo "  ⚠️  MCP deebo: not reachable (non-fatal)"
      fi

      # Check MCP chuck-norris
      if curl -sf --max-time 5 "$BASE_URL/mcp/chuck-norris/status" > /dev/null 2>&1; then
        echo "  ✅ MCP chuck-norris: OK"
      else
        echo "  ⚠️  MCP chuck-norris: not reachable (non-fatal)"
      fi

      echo "✅ Health pulse: All critical services responding"
    '';
  }}/bin/health-check";
}
