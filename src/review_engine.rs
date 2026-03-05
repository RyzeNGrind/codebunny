//! Review Engine — orchestrates AST parsing, static analysis, and LLM review

use anyhow::Result;
use serde::{Deserialize, Serialize};

use crate::llm_router::{LlmRouter, ReviewTask};
use crate::mcp_bridge::{DiffHunk, McpBridge, McpFinding};

/// A generated review comment
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ReviewComment {
    pub path: String,
    pub line: Option<u32>,
    pub side: CommentSide,
    pub body: String,
    pub severity: String,
    pub source: String,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
#[serde(rename_all = "UPPERCASE")]
pub enum CommentSide {
    #[default]
    Right,
    Left,
}

/// Pull request metadata fetched from GitHub
#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct PullRequest {
    pub number: u64,
    pub title: String,
    pub body: Option<String>,
    pub base_sha: String,
    pub head_sha: String,
    pub diff: String,
    pub files: Vec<ChangedFile>,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct ChangedFile {
    pub filename: String,
    pub status: String,
    pub patch: Option<String>,
}

/// GitHub API response shapes (minimal)
#[derive(Debug, Deserialize)]
struct GithubPr {
    number: u64,
    title: String,
    body: Option<String>,
    base: GithubRef,
    head: GithubRef,
}

#[derive(Debug, Deserialize)]
struct GithubRef {
    sha: String,
}

#[derive(Debug, Deserialize)]
struct GithubFile {
    filename: String,
    status: String,
    patch: Option<String>,
}

/// Orchestrates the full review pipeline
pub struct ReviewEngine {
    github_token: String,
    llm: LlmRouter,
    mcp: McpBridge,
    client: reqwest::Client,
}

impl ReviewEngine {
    pub async fn new(github_token: impl Into<String>) -> Result<Self> {
        Ok(Self {
            github_token: github_token.into(),
            llm: LlmRouter::from_env(),
            mcp: McpBridge::from_env(),
            client: reqwest::Client::builder()
                .user_agent("codebunny/0.1.0")
                .build()?,
        })
    }

    /// Check if an MCP server is reachable (used by health endpoints)
    pub async fn mcp_ping(&self, server: &str) -> bool {
        self.mcp.ping(server).await
    }

    /// Run the full review pipeline for a PR
    pub async fn review_pr(&self, repo: &str, pr_number: u64) -> Result<Vec<ReviewComment>> {
        tracing::info!(%repo, pr_number, "Fetching PR");

        // Fetch PR metadata
        let pr = self.fetch_pr(repo, pr_number).await?;
        tracing::debug!(title = %pr.title, files = pr.files.len(), "PR fetched");

        // Build diff hunks for analysis
        let hunks: Vec<DiffHunk> = pr
            .files
            .iter()
            .filter_map(|f| {
                f.patch.as_ref().map(|patch| DiffHunk {
                    file_path: f.filename.clone(),
                    old_content: String::new(), // simplified; full AST would use git show
                    new_content: patch.clone(),
                    language: detect_language(&f.filename),
                })
            })
            .collect();

        let mut comments = Vec::new();

        // MCP analysis (non-fatal)
        let mcp_findings = self.mcp.analyze_diff(&hunks).await.unwrap_or_default();
        for finding in mcp_findings {
            comments.push(mcp_finding_to_comment(finding));
        }

        // LLM review for each file
        for hunk in &hunks {
            let prompt = build_review_prompt(&pr, hunk);

            let task = classify_task(&hunk.file_path);
            match self.llm.generate(task, &prompt).await {
                Ok(llm_text) => {
                    // Parse LLM output into structured comments
                    let mut parsed = parse_llm_comments(llm_text, &hunk.file_path);
                    comments.append(&mut parsed);
                }
                Err(e) => {
                    tracing::warn!(file = %hunk.file_path, error = %e, "LLM review failed");
                }
            }
        }

        Ok(comments)
    }

    /// Post review comments to GitHub
    pub async fn post_review(
        &self,
        repo: &str,
        pr_number: u64,
        comments: &[ReviewComment],
    ) -> Result<()> {
        if comments.is_empty() {
            tracing::info!("No comments to post");
            return Ok(());
        }

        #[derive(Serialize)]
        struct ReviewRequest {
            commit_id: String,
            body: String,
            event: String,
            comments: Vec<GithubReviewComment>,
        }

        #[derive(Serialize)]
        struct GithubReviewComment {
            path: String,
            #[serde(skip_serializing_if = "Option::is_none")]
            line: Option<u32>,
            side: String,
            body: String,
        }

        let pr = self.fetch_pr(repo, pr_number).await?;

        let gh_comments: Vec<GithubReviewComment> = comments
            .iter()
            .filter_map(|c| {
                c.line.map(|_| GithubReviewComment {
                    path: c.path.clone(),
                    line: c.line,
                    side: "RIGHT".into(),
                    body: format!("**[{}]** {}", c.severity.to_uppercase(), c.body),
                })
            })
            .collect();

        let review_body = if gh_comments.is_empty() {
            // No inline comments — post as summary
            comments
                .iter()
                .map(|c| format!("- **{}**: {}", c.severity.to_uppercase(), c.body))
                .collect::<Vec<_>>()
                .join("\n")
        } else {
            format!("CodeBunny found {} issues.", comments.len())
        };

        let request = ReviewRequest {
            commit_id: pr.head_sha,
            body: review_body,
            event: "COMMENT".into(),
            comments: gh_comments,
        };

        let response = self
            .client
            .post(format!(
                "https://api.github.com/repos/{repo}/pulls/{pr_number}/reviews"
            ))
            .header("Authorization", format!("Bearer {}", self.github_token))
            .header("Accept", "application/vnd.github.v3+json")
            .json(&request)
            .send()
            .await?;

        if !response.status().is_success() {
            let status = response.status();
            let body = response.text().await.unwrap_or_default();
            anyhow::bail!("GitHub API error {status}: {body}");
        }

        tracing::info!(comments = comments.len(), "Review posted to GitHub");
        Ok(())
    }

    async fn fetch_pr(&self, repo: &str, pr_number: u64) -> Result<PullRequest> {
        let pr: GithubPr = self
            .client
            .get(format!(
                "https://api.github.com/repos/{repo}/pulls/{pr_number}"
            ))
            .header("Authorization", format!("Bearer {}", self.github_token))
            .header("Accept", "application/vnd.github.v3+json")
            .send()
            .await?
            .error_for_status()?
            .json()
            .await?;

        let files: Vec<GithubFile> = self
            .client
            .get(format!(
                "https://api.github.com/repos/{repo}/pulls/{pr_number}/files"
            ))
            .header("Authorization", format!("Bearer {}", self.github_token))
            .header("Accept", "application/vnd.github.v3+json")
            .send()
            .await?
            .error_for_status()?
            .json()
            .await?;

        Ok(PullRequest {
            number: pr.number,
            title: pr.title,
            body: pr.body,
            base_sha: pr.base.sha,
            head_sha: pr.head.sha,
            diff: String::new(),
            files: files
                .into_iter()
                .map(|f| ChangedFile {
                    filename: f.filename,
                    status: f.status,
                    patch: f.patch,
                })
                .collect(),
        })
    }
}

// ── Helpers ──────────────────────────────────────────────────────────────────

fn detect_language(path: &str) -> Option<String> {
    let ext = std::path::Path::new(path)
        .extension()
        .and_then(|e| e.to_str())?;
    Some(
        match ext {
            "rs" => "rust",
            "py" => "python",
            "js" | "mjs" => "javascript",
            "ts" | "tsx" => "typescript",
            "nix" => "nix",
            "go" => "go",
            "java" => "java",
            "c" | "h" => "c",
            "cpp" | "cc" | "cxx" | "hpp" => "cpp",
            _ => return None,
        }
        .to_string(),
    )
}

fn classify_task(path: &str) -> ReviewTask {
    let lower = path.to_lowercase();
    if lower.contains("security")
        || lower.contains("auth")
        || lower.contains("crypto")
        || lower.contains("secret")
        || lower.contains("password")
    {
        ReviewTask::Security
    } else if lower.ends_with(".md")
        || lower.ends_with(".rst")
        || lower.ends_with(".txt")
        || lower.contains("doc")
    {
        ReviewTask::Documentation
    } else {
        ReviewTask::CodeReview
    }
}

fn build_review_prompt(pr: &PullRequest, hunk: &DiffHunk) -> String {
    format!(
        "Review this pull request diff for correctness, security, and quality.\n\n\
         PR Title: {}\n\
         File: {}\n\
         Language: {}\n\n\
         Diff:\n```\n{}\n```\n\n\
         Provide specific, actionable feedback. Focus on bugs, security issues, and improvements.\n\
         Format each comment as: [LINE:<n>] <severity>: <message>",
        pr.title,
        hunk.file_path,
        hunk.language.as_deref().unwrap_or("unknown"),
        hunk.new_content,
    )
}

fn mcp_finding_to_comment(finding: McpFinding) -> ReviewComment {
    ReviewComment {
        path: finding.file_path,
        line: finding.line,
        side: CommentSide::Right,
        body: match &finding.suggestion {
            Some(s) => format!("{}\n\n💡 **Suggestion:** {}", finding.message, s),
            None => finding.message,
        },
        severity: finding.severity.to_string(),
        source: finding.source,
    }
}

fn parse_llm_comments(text: String, file_path: &str) -> Vec<ReviewComment> {
    let mut comments = Vec::new();

    for line in text.lines() {
        // Look for [LINE:<n>] pattern
        if let Some(rest) = line.strip_prefix("[LINE:") {
            if let Some(bracket) = rest.find(']') {
                let line_num: Option<u32> = rest[..bracket].parse().ok();
                let body = rest[bracket + 1..].trim();

                // Extract severity prefix (e.g. "warning: ...")
                let (severity, message) = if let Some(msg) = body.strip_prefix("error: ") {
                    ("error", msg)
                } else if let Some(msg) = body.strip_prefix("warning: ") {
                    ("warning", msg)
                } else if let Some(msg) = body.strip_prefix("info: ") {
                    ("info", msg)
                } else {
                    ("info", body)
                };

                if !message.is_empty() {
                    comments.push(ReviewComment {
                        path: file_path.to_string(),
                        line: line_num,
                        side: CommentSide::default(),
                        body: message.to_string(),
                        severity: severity.to_string(),
                        source: "llm".to_string(),
                    });
                }
            }
        }
    }

    // If no structured comments parsed, create a summary comment
    if comments.is_empty() && !text.trim().is_empty() {
        comments.push(ReviewComment {
            path: file_path.to_string(),
            line: None,
            side: CommentSide::Right,
            body: text.trim().to_string(),
            severity: "info".to_string(),
            source: "llm".to_string(),
        });
    }

    comments
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_detect_language() {
        assert_eq!(detect_language("src/main.rs"), Some("rust".into()));
        assert_eq!(detect_language("script.py"), Some("python".into()));
        assert_eq!(detect_language("flake.nix"), Some("nix".into()));
        assert_eq!(detect_language("unknown.xyz"), None);
    }

    #[test]
    fn test_classify_task_security() {
        assert_eq!(classify_task("src/auth/handler.rs"), ReviewTask::Security);
        assert_eq!(classify_task("crypto_utils.py"), ReviewTask::Security);
    }

    #[test]
    fn test_classify_task_docs() {
        assert_eq!(classify_task("README.md"), ReviewTask::Documentation);
        assert_eq!(classify_task("docs/guide.rst"), ReviewTask::Documentation);
    }

    #[test]
    fn test_classify_task_code_review() {
        assert_eq!(classify_task("src/main.rs"), ReviewTask::CodeReview);
    }

    #[test]
    fn test_parse_llm_comments_structured() {
        let text = "[LINE:42] warning: Missing error handling\n[LINE:10] error: Null dereference";
        let comments = parse_llm_comments(text.into(), "src/lib.rs");
        assert_eq!(comments.len(), 2);
        assert_eq!(comments[0].line, Some(42));
        assert_eq!(comments[0].severity, "warning");
        assert_eq!(comments[1].line, Some(10));
        assert_eq!(comments[1].severity, "error");
    }

    #[test]
    fn test_parse_llm_comments_fallback() {
        let text = "This code looks fine overall.";
        let comments = parse_llm_comments(text.into(), "src/lib.rs");
        assert_eq!(comments.len(), 1);
        assert_eq!(comments[0].line, None);
        assert_eq!(comments[0].severity, "info");
    }

    #[test]
    fn test_parse_llm_comments_empty() {
        let comments = parse_llm_comments(String::new(), "src/lib.rs");
        assert_eq!(comments.len(), 0);
    }
}
