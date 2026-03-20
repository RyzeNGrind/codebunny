# MCP Inspector app
# Launches the @modelcontextprotocol/inspector UI and prints endpoint hints
{ pkgs, ... }:

{
  type = "app";
  program = toString (pkgs.writeShellScript "mcp-inspector" ''
    set -euo pipefail

    echo "🔍 Launching MCP Inspector UI..."
    echo ""
    echo "Test endpoints:"
    echo "  CodeRabbit MCP : https://codebunny-coderabbit.ngrok-free.app/sse"
    echo "  GitHub MCP     : http://localhost:3002"
    echo "  deebo          : (unix socket / stdio)"
    echo "  chuck-norris   : (unix socket / stdio)"
    echo ""

    npx --yes @modelcontextprotocol/inspector

    echo "MCP Inspector running at http://localhost:3000"
  '');
}
