# cells/codebunny/packages/metrics.nix
#
# Runtime metrics collection for CodeBunny.  Outputs a JSON document that can
# be consumed by Prometheus / Grafana or piped directly into dashboards.
{ pkgs, lib, self }:

{
  codebunny-metrics = pkgs.writeShellScriptBin "codebunny-metrics" ''
    set -euo pipefail

    METRICS_DIR="''${CODEBUNNY_METRICS_DIR:-/var/lib/codebunny/metrics}"

    # Helper: read a metric file or return a default value
    read_metric() {
      local file="$METRICS_DIR/$1"
      local default="$2"
      if [ -r "$file" ]; then
        cat "$file"
      else
        echo "$default"
      fi
    }

    # Helper: check if an HTTP endpoint is healthy (returns true/false for JSON)
    http_ok() {
      local url="$1"
      if ${pkgs.curl}/bin/curl -sf --max-time 5 "$url" > /dev/null 2>&1; then
        echo "true"
      else
        echo "false"
      fi
    }

    # Resolve service port from environment (set by the systemd unit) or default
    PORT="''${CODEBUNNY_PORT:-8080}"

    ${pkgs.jq}/bin/jq -c -n \
      --argjson webhook_server    "$(http_ok http://localhost:$PORT/health)" \
      --argjson mcp_deebo         "$(http_ok http://localhost:$PORT/mcp/deebo/status)" \
      --argjson mcp_chuck         "$(http_ok http://localhost:$PORT/mcp/chuck-norris/status)" \
      --arg     timestamp         "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
      --argjson review_latency    "$(read_metric latency.txt 0)" \
      --argjson pr_queue_length   "$(read_metric queue.txt 0)" \
      --argjson llm_cache_hit_rate "$(read_metric cache_hits.txt 0)" \
      --argjson api_calls_today   "$(read_metric api_calls.txt 0)" \
      --argjson estimated_cost    "$(read_metric cost.txt 0)" \
      --argjson issues_found      "$(read_metric issues.txt 0)" \
      --argjson false_positive_rate "$(read_metric fp_rate.txt 0)" \
      '{
        timestamp:   $timestamp,
        health: {
          webhook_server:  $webhook_server,
          mcp_deebo:       $mcp_deebo,
          mcp_chuck:       $mcp_chuck
        },
        performance: {
          review_latency_ms:    $review_latency,
          pr_queue_length:      $pr_queue_length,
          llm_cache_hit_rate:   $llm_cache_hit_rate
        },
        cost: {
          api_calls_today:    $api_calls_today,
          estimated_cost_usd: $estimated_cost
        },
        quality: {
          issues_found:       $issues_found,
          false_positive_rate: $false_positive_rate
        }
      }'
  '';
}
