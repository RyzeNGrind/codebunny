//! CodeBunny CLI — FLOSS Nix-native code review agent
//!
//! Usage:
//!   codebunny review-pr --repo=owner/name --pr=N [--dry-run]
//!   codebunny health
//!   codebunny serve  (requires --features server)

use anyhow::Result;
use clap::{Parser, Subcommand};
use tracing_subscriber::EnvFilter;

use codebunny::review_engine::ReviewEngine;

#[derive(Parser)]
#[command(
    name = "codebunny",
    about = "🐰 CodeBunny — FLOSS code review agent",
    version
)]
struct Cli {
    #[command(subcommand)]
    command: Commands,

    /// Verbosity level (error|warn|info|debug|trace)
    #[arg(long, env = "RUST_LOG", default_value = "info")]
    log_level: String,
}

#[derive(Subcommand)]
enum Commands {
    /// Review a pull request
    ReviewPr {
        /// GitHub repository (owner/name)
        #[arg(long)]
        repo: String,

        /// Pull request number
        #[arg(long)]
        pr: u64,

        /// Dry run — print comments without posting
        #[arg(long, default_value_t = false)]
        dry_run: bool,

        /// GitHub token (or set GITHUB_TOKEN env var)
        #[arg(long, env = "GITHUB_TOKEN")]
        github_token: Option<String>,
    },

    /// Check service health (exit 0 = healthy)
    Health {
        /// Base URL of the CodeBunny server
        #[arg(long, env = "CODEBUNNY_URL", default_value = "http://localhost:8080")]
        url: String,
    },

    /// Start the webhook server (requires --features server)
    Serve {
        /// Port to listen on
        #[arg(long, env = "CODEBUNNY_PORT", default_value_t = 8080)]
        port: u16,
    },
}

#[tokio::main]
async fn main() -> Result<()> {
    let cli = Cli::parse();

    // Initialise structured logging
    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::new(&cli.log_level))
        .json()
        .init();

    match cli.command {
        Commands::ReviewPr {
            repo,
            pr,
            dry_run,
            github_token,
        } => {
            tracing::info!(%repo, pr, dry_run, "Starting PR review");

            let token = github_token
                .or_else(|| std::env::var("GITHUB_TOKEN").ok())
                .unwrap_or_default();

            let engine = ReviewEngine::new(token).await?;
            let comments: Vec<codebunny::review_engine::ReviewComment> =
                engine.review_pr(&repo, pr).await?;

            if dry_run {
                println!("{}", serde_json::to_string_pretty(&comments)?);
                println!(
                    "✅ Dry run complete — {} comments generated",
                    comments.len()
                );
            } else {
                engine.post_review(&repo, pr, &comments).await?;
                println!("✅ Review posted — {} comments", comments.len());
            }
        }

        Commands::Health { url } => {
            let client = reqwest::Client::builder()
                .timeout(std::time::Duration::from_secs(5))
                .build()?;

            let response = client.get(format!("{url}/health")).send().await;

            match response {
                Ok(resp) if resp.status().is_success() => {
                    println!("✅ CodeBunny server healthy at {url}");
                    std::process::exit(0);
                }
                Ok(resp) => {
                    eprintln!("❌ Server returned HTTP {}", resp.status());
                    std::process::exit(1);
                }
                Err(e) => {
                    eprintln!("❌ Cannot reach server: {e}");
                    std::process::exit(1);
                }
            }
        }

        Commands::Serve { port } => {
            eprintln!("The 'serve' command is provided by the codebunny-server binary.");
            eprintln!("Run: codebunny-server (port configured via CODEBUNNY_PORT={port})");
            std::process::exit(1);
        }
    }

    Ok(())
}
