# cells/codebunny/packages/mcp-apps.nix
# MCP Apps package for CodeBunny interactive UI visualizations in Cursor agent chat.
# Builds the React-based MCP App server using buildNpmPackage.
{ pkgs, ... }:

pkgs.buildNpmPackage rec {
  pname = "codebunny-mcp-apps";
  version = "1.0.0";

  src = ../../../src/mcp-apps;

  # Obtain by running the build once and using the hash from the error, or:
  #   prefetch-npm-deps package-lock.json
  npmDepsHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

  nativeBuildInputs = [ pkgs.makeWrapper ];

  buildPhase = ''
    runHook preBuild
    npm run build:mcp-apps
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p $out/{lib,bin}
    cp -r dist $out/lib/mcp-apps

    makeWrapper ${pkgs.nodejs}/bin/node $out/bin/codebunny-mcp-app \
      --add-flags "$out/lib/mcp-apps/server.js"

    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "MCP App server for CodeBunny interactive review visualizations";
    homepage = "https://github.com/RyzeNGrind/codebunny";
    license = licenses.mit;
    maintainers = [ ];
    platforms = platforms.unix;
  };
}
