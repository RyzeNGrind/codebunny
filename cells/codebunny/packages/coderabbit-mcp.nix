# CodeRabbit MCP server package
# Wraps bradthebeeble/coderabbitai-mcp as a Nix-native derivation
{ pkgs, ... }:

pkgs.buildNpmPackage rec {
  pname = "coderabbit-mcp";
  version = "1.0.0";

  src = pkgs.fetchFromGitHub {
    owner = "bradthebeeble";
    repo = "coderabbitai-mcp";
    # TODO: Pin to a specific commit or tag for reproducible builds.
    # Replace with the desired revision, e.g.:
    #   rev = "v1.0.0";  or  rev = "abc1234";
    # Obtain the sha256 with:
    #   nix-prefetch-github bradthebeeble coderabbitai-mcp --rev <rev>
    rev = "main";
    sha256 = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  };

  # Obtain by running the build once and using the hash from the error, or:
  #   prefetch-npm-deps package-lock.json
  npmDepsHash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";

  nativeBuildInputs = [ pkgs.makeWrapper ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/bin
    cp -r dist $out/

    makeWrapper ${pkgs.nodejs}/bin/node $out/bin/coderabbit-mcp \
      --add-flags "$out/dist/index.js"

    runHook postInstall
  '';

  meta = with pkgs.lib; {
    description = "MCP server for CodeRabbit AI reviews";
    homepage = "https://github.com/bradthebeeble/coderabbitai-mcp";
    license = licenses.mit;
    maintainers = [ ];
    platforms = platforms.unix;
  };
}
