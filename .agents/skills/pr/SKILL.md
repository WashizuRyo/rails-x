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

Wait with `gh event listen` instead of polling or `gh pr checks --watch`. CI and CodeRabbit each send this event when they complete:

```sh
gh event listen --resource <PR URL> \
  --event com.github.pull_request.check_suite.status.changed.v1 --timeout 10m
```

1. Run it in the background. Earlier events are not replayed, so run `gh pr checks` once it prints `Listening for events.`
2. If checks are still pending, wait for it to exit, then start it again and repeat step 1. Exit status 8 is a timeout, not a failure.
3. Once no checks are pending, stop the listener and read the reviews and comments.

It requires `gh` 2.105.0 or later and is a preview. If it is unavailable, use `gh pr checks --watch --interval 30`.

Report the PR URL, verification results, and any blockers. Leave merging and auto-merge to the user.
