//! CodeBunny webhook server entry point

#[cfg(feature = "server")]
mod server_impl {
    use axum::{
        extract::{Json, Path, State},
        http::{HeaderMap, StatusCode},
        response::IntoResponse,
        routing::{get, post},
        Router,
    };
    use hmac::{Hmac, Mac};
    use serde::{Deserialize, Serialize};
    use sha2::Sha256;
    use std::sync::Arc;
    use tokio::net::TcpListener;

    use codebunny::review_engine::ReviewEngine;

    #[derive(Clone)]
    pub struct AppState {
        pub engine: Arc<ReviewEngine>,
        pub webhook_secret: String,
    }

    #[derive(Serialize)]
    struct HealthResponse {
        status: &'static str,
        version: &'static str,
        uptime_secs: u64,
    }

    #[derive(Serialize)]
    struct McpStatusResponse {
        server: String,
        reachable: bool,
    }

    #[derive(Deserialize)]
    pub struct ReviewRequest {
        repo: String,
        pr: u64,
        #[serde(default)]
        dry_run: bool,
    }

    #[derive(Serialize)]
    struct ReviewResponse {
        comments: usize,
        status: &'static str,
    }

    // Health endpoint
    async fn health() -> impl IntoResponse {
        let start = std::time::UNIX_EPOCH;
        let now = std::time::SystemTime::now()
            .duration_since(start)
            .unwrap_or_default()
            .as_secs();

        Json(HealthResponse {
            status: "ok",
            version: env!("CARGO_PKG_VERSION"),
            uptime_secs: now,
        })
    }

    // MCP status endpoint
    async fn mcp_status(
        Path(server): Path<String>,
        State(state): State<Arc<AppState>>,
    ) -> impl IntoResponse {
        let reachable = state.engine.mcp_ping(&server).await;
        Json(McpStatusResponse {
            server: server.clone(),
            reachable,
        })
    }

    // Manual review trigger
    async fn review(
        State(state): State<Arc<AppState>>,
        Json(req): Json<ReviewRequest>,
    ) -> impl IntoResponse {
        match state.engine.review_pr(&req.repo, req.pr).await {
            Ok(comments) => {
                if req.dry_run {
                    tracing::info!(
                        repo = %req.repo,
                        pr = req.pr,
                        comments = comments.len(),
                        "Dry run review completed"
                    );
                } else {
                    let _ = state.engine.post_review(&req.repo, req.pr, &comments).await;
                }
                (
                    StatusCode::OK,
                    Json(ReviewResponse {
                        comments: comments.len(),
                        status: "ok",
                    }),
                )
            }
            Err(e) => {
                tracing::error!(error = %e, "Review failed");
                (
                    StatusCode::INTERNAL_SERVER_ERROR,
                    Json(ReviewResponse {
                        comments: 0,
                        status: "error",
                    }),
                )
            }
        }
    }

    // GitHub webhook handler
    async fn github_webhook(
        State(state): State<Arc<AppState>>,
        headers: HeaderMap,
        body: axum::body::Bytes,
    ) -> impl IntoResponse {
        // Verify webhook signature
        if !state.webhook_secret.is_empty() {
            let sig = headers
                .get("X-Hub-Signature-256")
                .and_then(|v| v.to_str().ok())
                .unwrap_or("");

            if !verify_github_signature(&state.webhook_secret, &body, sig) {
                return StatusCode::UNAUTHORIZED.into_response();
            }
        }

        let event = headers
            .get("X-GitHub-Event")
            .and_then(|v| v.to_str().ok())
            .unwrap_or("");

        if event != "pull_request" {
            return StatusCode::OK.into_response();
        }

        #[derive(Deserialize)]
        struct WebhookPayload {
            action: String,
            number: u64,
            repository: RepoInfo,
            pull_request: PrInfo,
        }

        #[derive(Deserialize)]
        struct RepoInfo {
            full_name: String,
        }

        #[derive(Deserialize)]
        struct PrInfo {
            draft: bool,
            user: UserInfo,
        }

        #[derive(Deserialize)]
        struct UserInfo {
            #[serde(rename = "type")]
            user_type: String,
        }

        if let Ok(payload) = serde_json::from_slice::<WebhookPayload>(&body) {
            let action = payload.action.as_str();

            // Only review on open or synchronize, skip drafts and bots
            if (action == "opened" || action == "synchronize")
                && !payload.pull_request.draft
                && payload.pull_request.user.user_type != "Bot"
            {
                let engine = state.engine.clone();
                let repo = payload.repository.full_name;
                let pr = payload.number;

                tokio::spawn(async move {
                    match engine.review_pr(&repo, pr).await {
                        Ok(comments) => {
                            if let Err(e) = engine.post_review(&repo, pr, &comments).await {
                                tracing::error!(error = %e, "Failed to post review");
                            }
                        }
                        Err(e) => {
                            tracing::error!(error = %e, "Review failed");
                        }
                    }
                });
            }
        }

        StatusCode::ACCEPTED.into_response()
    }

    fn verify_github_signature(secret: &str, body: &[u8], signature: &str) -> bool {
        let sig = signature.strip_prefix("sha256=").unwrap_or("");
        if sig.is_empty() {
            return false;
        }

        let Ok(sig_bytes) = hex::decode(sig) else {
            return false;
        };

        type HmacSha256 = Hmac<Sha256>;
        let Ok(mut mac) = HmacSha256::new_from_slice(secret.as_bytes()) else {
            return false;
        };
        mac.update(body);
        mac.verify_slice(&sig_bytes).is_ok()
    }

    pub async fn run(port: u16) -> anyhow::Result<()> {
        let github_token = std::env::var("GITHUB_TOKEN").unwrap_or_default();
        let webhook_secret = std::env::var("CODEBUNNY_WEBHOOK_SECRET").unwrap_or_default();

        let engine = Arc::new(ReviewEngine::new(github_token).await?);

        let state = Arc::new(AppState {
            engine,
            webhook_secret,
        });

        let app = Router::new()
            .route("/health", get(health))
            .route("/review", post(review))
            .route("/webhook/github", post(github_webhook))
            .route("/mcp/:server/status", get(mcp_status))
            .with_state(state);

        let addr = format!("0.0.0.0:{port}");
        tracing::info!(addr = %addr, "Starting CodeBunny server");

        let listener = TcpListener::bind(&addr).await?;
        axum::serve(listener, app).await?;

        Ok(())
    }
}

#[cfg(feature = "server")]
pub use server_impl::run;

fn main() -> anyhow::Result<()> {
    use tracing_subscriber::EnvFilter;

    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::from_default_env())
        .json()
        .init();

    let port: u16 = std::env::var("CODEBUNNY_PORT")
        .ok()
        .and_then(|p| p.parse().ok())
        .unwrap_or(8080);

    #[cfg(feature = "server")]
    {
        tokio::runtime::Runtime::new()?.block_on(run(port))?;
        Ok(())
    }

    #[cfg(not(feature = "server"))]
    {
        eprintln!("Server feature not compiled in");
        std::process::exit(1);
    }
}
