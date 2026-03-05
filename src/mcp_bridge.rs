//! MCP Bridge — connects to deebo (debugging) and chuck-norris (type-safety)

use anyhow::{anyhow, Result};
use serde::{Deserialize, Serialize};
use std::time::Duration;

/// A diff hunk for MCP analysis
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct DiffHunk {
    pub file_path: String,
    pub old_content: String,
    pub new_content: String,
    pub language: Option<String>,
}

/// A finding from MCP analysis
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct McpFinding {
    pub source: String,
    pub severity: FindingSeverity,
    pub file_path: String,
    pub line: Option<u32>,
    pub message: String,
    pub suggestion: Option<String>,
}

#[derive(Debug, Clone, Serialize, Deserialize, PartialEq, Eq)]
#[serde(rename_all = "lowercase")]
pub enum FindingSeverity {
    Error,
    Warning,
    Info,
    Hint,
}

impl std::fmt::Display for FindingSeverity {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match self {
            FindingSeverity::Error => write!(f, "error"),
            FindingSeverity::Warning => write!(f, "warning"),
            FindingSeverity::Info => write!(f, "info"),
            FindingSeverity::Hint => write!(f, "hint"),
        }
    }
}

/// Configuration for a single MCP server
#[derive(Debug, Clone)]
pub struct McpServerConfig {
    pub name: String,
    pub base_url: String,
}

impl McpServerConfig {
    pub fn deebo(base_url: impl Into<String>) -> Self {
        Self {
            name: "deebo".into(),
            base_url: base_url.into(),
        }
    }

    pub fn chuck_norris(base_url: impl Into<String>) -> Self {
        Self {
            name: "chuck-norris".into(),
            base_url: base_url.into(),
        }
    }
}

/// Bridge to MCP servers (deebo + chuck-norris)
pub struct McpBridge {
    deebo: Option<McpServerConfig>,
    chuck_norris: Option<McpServerConfig>,
    client: reqwest::Client,
}

impl McpBridge {
    pub fn new(servers: Vec<McpServerConfig>) -> Self {
        let client = reqwest::Client::builder()
            .timeout(Duration::from_secs(30))
            .build()
            .expect("failed to build HTTP client");

        let deebo = servers.iter().find(|s| s.name == "deebo").cloned();
        let chuck_norris = servers.iter().find(|s| s.name == "chuck-norris").cloned();

        Self {
            deebo,
            chuck_norris,
            client,
        }
    }

    /// Build from environment (DEEBO_URL, CHUCK_NORRIS_URL)
    pub fn from_env() -> Self {
        let mut servers = Vec::new();

        if let Ok(url) = std::env::var("DEEBO_URL") {
            if !url.is_empty() {
                servers.push(McpServerConfig::deebo(url));
            }
        }

        if let Ok(url) = std::env::var("CHUCK_NORRIS_URL") {
            if !url.is_empty() {
                servers.push(McpServerConfig::chuck_norris(url));
            }
        }

        Self::new(servers)
    }

    /// Run full MCP analysis: type-safety + debugging hints
    pub async fn analyze_diff(&self, hunks: &[DiffHunk]) -> Result<Vec<McpFinding>> {
        let mut findings = Vec::new();

        // Type-safety analysis (chuck-norris)
        if let Some(cn) = &self.chuck_norris {
            match self.call_mcp(cn, "validate_types", hunks).await {
                Ok(mut f) => findings.append(&mut f),
                Err(e) => tracing::warn!(error = %e, "chuck-norris MCP unavailable"),
            }
        }

        // Debugging analysis (deebo)
        if let Some(deebo) = &self.deebo {
            match self.call_mcp(deebo, "debug_analysis", hunks).await {
                Ok(mut f) => findings.append(&mut f),
                Err(e) => tracing::warn!(error = %e, "deebo MCP unavailable"),
            }
        }

        Ok(findings)
    }

    /// Check if an MCP server is reachable
    pub async fn ping(&self, server_name: &str) -> bool {
        let server = match server_name {
            "deebo" => self.deebo.as_ref(),
            "chuck-norris" => self.chuck_norris.as_ref(),
            _ => return false,
        };

        match server {
            None => false,
            Some(s) => self
                .client
                .get(format!("{}/health", s.base_url))
                .send()
                .await
                .map(|r| r.status().is_success())
                .unwrap_or(false),
        }
    }

    async fn call_mcp(
        &self,
        server: &McpServerConfig,
        method: &str,
        hunks: &[DiffHunk],
    ) -> Result<Vec<McpFinding>> {
        #[derive(Serialize)]
        struct McpRequest<'a> {
            method: &'a str,
            hunks: &'a [DiffHunk],
        }

        let response = self
            .client
            .post(format!("{}/analyze", server.base_url))
            .json(&McpRequest { method, hunks })
            .send()
            .await?;

        if !response.status().is_success() {
            let status = response.status();
            return Err(anyhow!("MCP server {} returned HTTP {status}", server.name));
        }

        let findings: Vec<McpFinding> = response.json().await?;
        Ok(findings)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_severity_display() {
        assert_eq!(FindingSeverity::Error.to_string(), "error");
        assert_eq!(FindingSeverity::Warning.to_string(), "warning");
    }

    #[test]
    fn test_bridge_no_servers() {
        let bridge = McpBridge::new(vec![]);
        assert!(bridge.deebo.is_none());
        assert!(bridge.chuck_norris.is_none());
    }

    #[test]
    fn test_bridge_server_assignment() {
        let bridge = McpBridge::new(vec![
            McpServerConfig::deebo("http://localhost:9001"),
            McpServerConfig::chuck_norris("http://localhost:9002"),
        ]);
        assert!(bridge.deebo.is_some());
        assert!(bridge.chuck_norris.is_some());
        assert_eq!(
            bridge.deebo.expect("deebo should be Some").base_url,
            "http://localhost:9001"
        );
    }
}
