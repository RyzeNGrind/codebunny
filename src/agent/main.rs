//! CodeBunny async background agent

fn main() -> anyhow::Result<()> {
    use tracing_subscriber::EnvFilter;

    tracing_subscriber::fmt()
        .with_env_filter(EnvFilter::from_default_env())
        .json()
        .init();

    #[cfg(feature = "agent")]
    {
        tokio::runtime::Runtime::new()?.block_on(run_agent())?;
        Ok(())
    }

    #[cfg(not(feature = "agent"))]
    {
        eprintln!("Agent feature not compiled in");
        std::process::exit(1);
    }
}

#[cfg(feature = "agent")]
async fn run_agent() -> anyhow::Result<()> {
    use tokio_cron_scheduler::{Job, JobScheduler};

    tracing::info!("Starting CodeBunny agent");

    let scheduler = JobScheduler::new().await?;

    // Health check every 30 seconds
    scheduler
        .add(Job::new_async("every 30 seconds", |_uuid, _lock| {
            Box::pin(async {
                let client = reqwest::Client::builder()
                    .timeout(std::time::Duration::from_secs(5))
                    .build()
                    .expect("client");

                let base = std::env::var("CODEBUNNY_URL")
                    .unwrap_or_else(|_| "http://localhost:8080".into());

                match client.get(format!("{base}/health")).send().await {
                    Ok(r) if r.status().is_success() => {
                        tracing::debug!("Agent health check: OK");
                    }
                    Ok(r) => {
                        tracing::warn!(status = %r.status(), "Agent health check: degraded");
                    }
                    Err(e) => {
                        tracing::error!(error = %e, "Agent health check: failed");
                    }
                }
            })
        })?)
        .await?;

    scheduler.start().await?;

    tracing::info!("Agent running — press Ctrl-C to stop");

    // Keep running until signal
    tokio::signal::ctrl_c().await?;
    tracing::info!("Agent stopping");

    Ok(())
}
