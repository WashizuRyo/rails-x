---
name: pr
description: Create rails-x pull requests and address CI failures and CodeRabbit feedback on new or existing PRs.
---

# Pull requests

## Create a PR

Run the checks in `AGENTS.md`, commit the requested changes, and push. Confirm scope before committing ambiguous changes.

Follow the [PR template](../../../.github/pull_request_template.md). Reuse an open PR for the same base and head, or create a ready-for-review PR unless a draft was requested.

Avoid terminology introduced or agreed on in AI agent sessions unless it is already established in the project. Write the PR so reviewers can understand it without seeing those sessions.

### Show the change

If the PR changes anything a user can see, including messages and emails, put screenshots or a screen recording at the end of the Changes section, so that the reviewer can see the result. Do not add a section for them.

- Use a screenshot for a state, and a short recording for steps or movement. If the PR changes an existing screen, show it before and after, side by side in a table. Take both at the same window size. The table makes them small, so repeat them at full size in a closed `<details>` below it:

  ```md
  | Before | After |
  | --- | --- |
  | ![Home without times](./before.png) | ![Home with times](./after.png) |

  <details>
  <summary>Full size</summary>

  Before

  ![Home without times](./before.png)

  After

  ![Home with times](./after.png)

  </details>
  ```
- Show only typical cases of what this PR changes, not every case or page. One for each changed screen is usually enough. Above each one, write the page's path and who did what, such as `/users/password/edit`: 期限切れのリンクから、パスワードを変えようとした. Leave tokens out of the path.
- Put a red frame around what changed, so that the reviewer finds it at a glance. In a before and after pair, frame only the after image. If something was removed, frame it in the before image. Skip the frame if the whole page is new. Add it in the browser just before you take the screenshot, not in the app's code. `outline` does not move the layout:

  ```sh
  agent-browser eval 'document.querySelectorAll("<selector>").forEach(e => { e.style.outline = "3px solid red"; e.style.outlineOffset = "3px" })'
  agent-browser screenshot ./after.png
  ```
- Run the app locally with seed data. The repository is public, so never show production, real email or IP addresses, tokens, or local paths. Look at every file before you upload it.
- Do not commit the files. Refer to them in the body, and attach them; `gh` uploads each one and replaces its path:

  ```sh
  # body.md contains ![Error for an expired link](./expired.png) and ![](./sign-up.mp4)
  gh pr create --title "<title>" --body-file body.md --attach ./expired.png --attach ./sign-up.mp4
  ```

  Use `gh pr edit <number>` with the same options for an open PR.
- Open the PR afterwards and check that every image and video is displayed. Take them again when a later commit changes what they show.

## Address CI and CodeRabbit

Fix in-scope CI failures and CodeRabbit findings, verify the fixes, and push to the PR branch. Ask the user about findings that require a product decision or scope change. Update the PR title and body, then reply to fixed threads with the fix and commit and resolve them.

Wait for required CI to pass and CodeRabbit to finish or be rate limited on the latest commit. [Request a review](https://docs.coderabbit.ai/guides/commands) if needed. Repeat until no actionable findings remain.

Wait with `gh event listen` instead of polling or `gh pr checks --watch`. CI and CodeRabbit each send this event when they complete:

```sh
gh event listen --resource <PR URL> --follow \
  --event com.github.pull_request.check_suite.status.changed.v1 --timeout 30m
```

1. Run it in the background with stderr redirected to a file. Use a tool that notifies you of each output line, such as Monitor. If you are only notified when a command exits, omit `--follow`.
2. Earlier events are not replayed. Each time stderr shows `Listening for events.`, including after a reconnection, run `gh pr checks`.
3. Run `gh pr checks` after each event and when the listener exits. Exit status 8 from the listener is a timeout, not a failure. If the checks are not finished and the listener has exited, start it again from step 1.
4. The checks are finished when both CI and CodeRabbit are listed and none are pending. CodeRabbit can take a while to appear after a push. Then stop the listener and read the reviews and comments. If CodeRabbit is `skipping`, the latest commit was not reviewed; see [Skipped CodeRabbit reviews](#skipped-coderabbit-reviews).

It requires `gh` 2.105.0 or later and is a preview. If it is unavailable, use `gh pr checks --watch --interval 30`, and repeat it every 30 seconds until step 4 is satisfied.

Report the PR URL, verification results, and any blockers. Leave merging and auto-merge to the user.

### Skipped CodeRabbit reviews

`gh pr checks` lists CodeRabbit as `skipping` and still exits with status 0 when it did not review the latest commit. Check the reason:

```sh
gh api repos/{owner}/{repo}/commits/<head SHA>/check-runs \
  --jq '.check_runs[] | select(.name == "CodeRabbit") | .output.title'
```

- `Review rate limited`: continue without the review. Do not wait for the limit to reset or request a review. Still address findings from earlier reviews, and report that the latest commit was not reviewed.
- Any other title, such as `Review paused`: follow the instructions in CodeRabbit's summary comment.

Reviews are limited per hour across PRs, and each push can use one. Fix all current findings before pushing. Do not enable usage-based reviews, because they are billed.
