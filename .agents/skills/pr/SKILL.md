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
gh event listen --resource <PR URL> --follow \
  --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m
```

1. Run it in the background with stderr redirected to a file. Use a tool that notifies you of each output line, such as Monitor. If you are only notified when a command exits, omit `--follow`.
2. Earlier events are not replayed. Each time stderr shows `Listening for events.`, including after a reconnection, run `gh pr checks`.
3. Run `gh pr checks` after each event and when the listener exits. Exit status 8 from the listener is a timeout, not a failure. If the checks are not finished and the listener has exited, start it again from step 1.
4. The checks are finished when both CI and CodeRabbit are listed and none are pending. CodeRabbit can take a while to appear after a push. Then stop the listener and read the reviews and comments. If CodeRabbit is `skipping`, the latest commit was not reviewed; see [CodeRabbit rate limit](#coderabbit-rate-limit).

It requires `gh` 2.105.0 or later and is a preview. If it is unavailable, use `gh pr checks --watch --interval 30`, and repeat it every 30 seconds until step 4 is satisfied.

Report the PR URL, verification results, and any blockers. Leave merging and auto-merge to the user.

### CodeRabbit rate limit

When the review limit is reached, `gh pr checks` lists CodeRabbit as `skipping` and still exits with status 0. Do not treat this as a finished review.

1. Confirm the cause. Continue only if the title is `Review rate limited`. For any other title, such as `Review paused`, follow the instructions in CodeRabbit's summary comment instead:

   ```sh
   gh api repos/{owner}/{repo}/commits/<head SHA>/check-runs \
     --jq '.check_runs[] | select(.name == "CodeRabbit") | .output.title'
   ```

2. Find `Next included review available in N minutes` in CodeRabbit's summary comment on the PR. Count from the comment's `updated_at`, because CodeRabbit edits the same comment.
3. After that time, comment `@coderabbitai review` once. Requests made earlier are also rejected.
4. Wait until CodeRabbit's check or summary comment is updated after your request. Until then, they still show the old result, so do not request again. If the new result is also rate limited, repeat from step 2.

Reviews are limited per hour across PRs, and each push can use one. Fix all current findings before pushing. Do not enable usage-based reviews, because they are billed.
