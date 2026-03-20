//! LLM Router — task-aware, multi-provider with failover
//!
//! Priority chain: groq (1) → cerebras (2) → together (3)
//! Task routing: code-review → qwen2.5-coder-32b
//!               security    → granite-guardian-3.1-8b
//!               docs        → llama-3.3-70b-versatile

use anyhow::{anyhow, Result};
use serde::{Deserialize, Serialize};
use std::time::Duration;

/// Task category for model routing
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ReviewTask {
    CodeReview,
    Security,
    Documentation,
}

impl ReviewTask {
    /// Return the preferred model for this task
    pub fn preferred_model(&self) -> &'static str {
        match self {
            ReviewTask::CodeReview => "qwen2.5-coder-32b-instruct",
            ReviewTask::Security => "granite-guardian-3.1-8b",
            ReviewTask::Documentation => "llama-3.3-70b-versatile",
        }
    }
}

/// A single LLM provider configuration
#[derive(Debug, Clone)]
pub struct ProviderConfig {
    pub name: String,
    pub base_url: String,
    pub api_key: String,
    pub priority: u8,
}

impl ProviderConfig {
    pub fn groq(api_key: impl Into<String>) -> Self {
        Self {
            name: "groq".into(),
            base_url: "https://api.groq.com/openai/v1".into(),
            api_key: api_key.into(),
            priority: 1,
        }
    }

    pub fn cerebras(api_key: impl Into<String>) -> Self {
        Self {
            name: "cerebras".into(),
            base_url: "https://api.cerebras.ai/v1".into(),
            api_key: api_key.into(),
            priority: 2,
        }
    }

    pub fn together(api_key: impl Into<String>) -> Self {
        Self {
            name: "together".into(),
            base_url: "https://api.together.xyz/v1".into(),
            api_key: api_key.into(),
            priority: 3,
        }
    }
}

#[derive(Debug, Serialize, Deserialize)]
struct ChatMessage {
    role: String,
    content: String,
}

#[derive(Debug, Serialize)]
struct ChatRequest {
    model: String,
    messages: Vec<ChatMessage>,
    max_tokens: u32,
    temperature: f32,
}

#[derive(Debug, Deserialize)]
struct ChatResponse {
    choices: Vec<ChatChoice>,
}

#[derive(Debug, Deserialize)]
struct ChatChoice {
    message: ChatMessage,
}

/// Routes LLM requests across providers with automatic failover
pub struct LlmRouter {
    providers: Vec<ProviderConfig>,
    client: reqwest::Client,
}

impl LlmRouter {
    pub fn new(mut providers: Vec<ProviderConfig>) -> Self {
        // Sort by priority (ascending)
        providers.sort_by_key(|p| p.priority);
        let client = reqwest::Client::builder()
            .timeout(Duration::from_secs(60))
            .build()
            .expect("failed to build HTTP client");
        Self { providers, client }
    }

    /// Build from environment variables (GROQ_KEY, CEREBRAS_KEY, TOGETHER_KEY)
    pub fn from_env() -> Self {
        let mut providers = Vec::new();
        if let Ok(k) = std::env::var("GROQ_KEY") {
            if !k.is_empty() {
                providers.push(ProviderConfig::groq(k));
            }
        }
        if let Ok(k) = std::env::var("CEREBRAS_KEY") {
            if !k.is_empty() {
                providers.push(ProviderConfig::cerebras(k));
            }
        }
        if let Ok(k) = std::env::var("TOGETHER_KEY") {
            if !k.is_empty() {
                providers.push(ProviderConfig::together(k));
            }
        }
        Self::new(providers)
    }

    /// Generate text with automatic provider failover
    pub async fn generate(&self, task: ReviewTask, prompt: &str) -> Result<String> {
        let model = task.preferred_model().to_string();

        for provider in &self.providers {
            tracing::debug!(
                provider = %provider.name,
                model = %model,
                "Trying LLM provider"
            );

            match self.call_provider(provider, &model, prompt).await {
                Ok(response) => {
                    tracing::info!(provider = %provider.name, "LLM request succeeded");
                    return Ok(response);
                }
                Err(e) => {
                    tracing::warn!(
                        provider = %provider.name,
                        error = %e,
                        "Provider failed, trying next"
                    );
                }
            }
        }

        Err(anyhow!("All LLM providers exhausted"))
    }

    async fn call_provider(
        &self,
        provider: &ProviderConfig,
        model: &str,
        prompt: &str,
    ) -> Result<String> {
        let request = ChatRequest {
            model: model.to_string(),
            messages: vec![
                ChatMessage {
                    role: "system".into(),
                    content: "You are CodeBunny, an expert code reviewer. Provide precise, actionable feedback.".into(),
                },
                ChatMessage {
                    role: "user".into(),
                    content: prompt.to_string(),
                },
            ],
            max_tokens: 4096,
            temperature: 0.1,
        };

        let response = self
            .client
            .post(format!("{}/chat/completions", provider.base_url))
            .bearer_auth(&provider.api_key)
            .json(&request)
            .send()
            .await?;

        if !response.status().is_success() {
            let status = response.status();
            let body = response.text().await.unwrap_or_default();
            return Err(anyhow!("HTTP {status}: {body}"));
        }

        let chat: ChatResponse = response.json().await?;
        chat.choices
            .into_iter()
            .next()
            .map(|c| c.message.content)
            .ok_or_else(|| anyhow!("Empty response from provider"))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_task_model_routing() {
        assert_eq!(
            ReviewTask::CodeReview.preferred_model(),
            "qwen2.5-coder-32b-instruct"
        );
        assert_eq!(
            ReviewTask::Security.preferred_model(),
            "granite-guardian-3.1-8b"
        );
        assert_eq!(
            ReviewTask::Documentation.preferred_model(),
            "llama-3.3-70b-versatile"
        );
    }

    #[test]
    fn test_provider_priority_ordering() {
        let router = LlmRouter::new(vec![
            ProviderConfig::together("k"),
            ProviderConfig::groq("k"),
            ProviderConfig::cerebras("k"),
        ]);
        let priorities: Vec<_> = router.providers.iter().map(|p| p.priority).collect();
        assert_eq!(priorities, vec![1, 2, 3]);
    }

    #[test]
    fn test_from_env_empty() {
        // Without any API keys set, should create router with no providers
        std::env::remove_var("GROQ_KEY");
        std::env::remove_var("CEREBRAS_KEY");
        std::env::remove_var("TOGETHER_KEY");
        let router = LlmRouter::from_env();
        assert!(router.providers.is_empty());
    }
}
