{ pkgs, crane, rust-overlay, src }:

let
  rustToolchain = pkgs.rust-bin.stable.latest.default;
  craneLib = (crane.mkLib pkgs).overrideToolchain rustToolchain;

  commonArgs = {
    inherit src;
    strictDeps = true;
    cargoExtraArgs = "--features server";

    buildInputs = with pkgs; [
      openssl
      pkg-config
    ] ++ pkgs.lib.optionals pkgs.stdenv.isDarwin [
      pkgs.libiconv
    ];

    nativeBuildInputs = with pkgs; [
      pkg-config
    ];
  };

  cargoArtifacts = craneLib.buildDepsOnly commonArgs;
in
craneLib.buildPackage (commonArgs // {
  inherit cargoArtifacts;

  pname = "codebunny-server";
  version = "0.1.0";

  meta = with pkgs.lib; {
    description = "CodeBunny — FastAPI-style webhook server for PR reviews";
    homepage = "https://github.com/RyzeNGrind/codebunny";
    license = licenses.asl20;
    mainProgram = "codebunny-server";
  };
})
