---
name: pr
description: Create rails-x pull requests and address CI failures and CodeRabbit feedback on new or existing PRs.
---

# Pull requests

## Create a PR

Run the checks in `AGENTS.md`, commit the requested changes, and push. Confirm scope before committing ambiguous changes.

Follow the [PR template](../../../.github/pull_request_template.md). Reuse an open PR for the same base and head, or create a ready-for-review PR unless a draft was requested.

Avoid terminology introduced or agreed on in AI agent sessions unless it is already established in the project. Write the PR so reviewers can understand it without seeing those sessions.

## Address CI and CodeRabbit

Fix in-scope CI failures and CodeRabbit findings, verify the fixes, and push to the PR branch. Ask the user about findings that require a product decision or scope change. Update the PR title and body, then reply to fixed threads with the fix and commit and resolve them.

Wait for required CI to pass and CodeRabbit to finish on the latest commit. [Request a review](https://docs.coderabbit.ai/guides/commands) if needed. Repeat until no actionable findings remain.

Report the PR URL, verification results, and any blockers. Leave merging and auto-merge to the user.
