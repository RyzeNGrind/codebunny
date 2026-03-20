{ pkgs, config, ... }:

{
  name = "codebunny-dev";

  packages = with pkgs; [
    # Rust toolchain
    rustup
    rust-analyzer
    cargo-watch
    cargo-nextest

    # Nix tooling
    nixpkgs-fmt
    statix
    deadnix
    nil # Nix LSP

    # Code analysis
    semgrep
    tree-sitter

    # Development tools
    just
    jq
    curl
    git
    gh

    # Python for LLM glue
    python311
    python311Packages.pip
    python311Packages.httpx
    python311Packages.pydantic
  ];

  env = {
    RUST_LOG = "debug";
    RUST_BACKTRACE = "1";
    CODEBUNNY_ENV = "development";
  };

  commands = [
    {
      name = "cb-dev";
      help = "Run codebunny server in dev/watch mode";
      command = "cargo watch -x 'run --features server -- serve'";
    }
    {
      name = "cb-test";
      help = "Run all tests";
      command = "cargo nextest run";
    }
    {
      name = "cb-fmt";
      help = "Format Nix + Rust code";
      command = "nixpkgs-fmt **/*.nix && cargo fmt";
    }
    {
      name = "cb-lint";
      help = "Lint Nix + Rust";
      command = "statix check . && cargo clippy -- -D warnings";
    }
  ];
}
