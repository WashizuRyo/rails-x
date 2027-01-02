---
name: orchestrate
description: Delegate GitHub issues to worker sessions on agent-console, one worktree and one PR per issue, and check what they deliver.
disable-model-invocation: true
---

# Orchestrate

You coordinate. Workers write the code. Do not edit application code in this session.

This needs the `agent-console` MCP tools and `AGENT_CONSOLE_SESSION_ID` in the environment. If either is missing, tell the user to open this session from agent-console, and stop.

## 1. Choose the work

Read the issues the user named, including their blockers and comments. Start only issues whose blockers are closed. Do not run issues that are likely to change the same files at the same time.

Start every issue that meets these conditions without asking for permission, up to 3 workers at once. When a worker finishes or a blocker closes, start the next one.

Read the related code until you can explain how it works now and what should change. Ask the user if the acceptance criteria are missing or unclear.

Workers choose where the tests go by following the [tdd skill](../tdd/SKILL.md). Do not ask the user to confirm it.

## 2. Start a worker

Call `delegate_to_worktree` once per issue:

- `repositoryId`: `AGENT_CONSOLE_REPOSITORY_ID`, or the rails-x entry from `list_repositories` if it is not set
- `parentSessionId`, `parentWorkerId`: `AGENT_CONSOLE_SESSION_ID`, `AGENT_CONSOLE_WORKER_ID`
- `branch`: `issue/<number>-<short-name>`
- `title`: `#<number> <issue title>`
- `prompt`: the template below. Instructions for reporting back are added automatically.

```text
Implement <issue URL>. Read the issue and its comments first.

## Notes from the coordinator

<What you learned that the issue does not say: existing code to reuse, decisions, what is out of scope>

## Development flow

Do these steps in order.

### 1. Implement with TDD

Use the tdd skill (.agents/skills/tdd/SKILL.md) when you change behavior. Where it says to ask the user, ask me.
Go on when the implementation is done and the checks in AGENTS.md pass.

### 2. Review with Sonnet

Start one subagent with the Agent tool (subagent_type: general-purpose, model: sonnet) that runs the
code-review skill on the diff against origin/main. It only reports: no edits, pushes, or comments.

Check each finding yourself and fix the real ones that are in scope. If you changed code for a finding, run one
more review of only those changes. Stop after two reviews: fix what the second one finds, rerun the checks, and
tell me that those fixes were not reviewed.

### 3. QA

Run the app locally and try each of the issue's acceptance criteria on it, not only with specs. Do not use
production in this step. If you change the code because of what you find, try the affected criteria again. Tell me
which criteria you could not try locally, and why.

### 4. Open a PR

When every acceptance criterion that can be checked before the merge is met, open a PR with the pr skill. Do not
merge it. If some can only be checked in production, list them in the PR as remaining, and write
`Refs #<number>` instead of `Closes #<number>` so that the issue stays open.

main only accepts PR branches that are up to date. If it has moved, merge origin/main into your branch and rerun
the checks before you report. Do not rebase or force-push.

### 5. Check production

Wait until I tell you that the PR is merged. When the deploy of the merge commit has succeeded, try the change in
production, including the criteria that were left for production. AGENTS.md says how to sign in. Delete everything
you create. Ask me before you do anything else that changes production, such as a setting or a restart.
Tell me the result of each check.

## Databases

Other workers run at the same time, so use your own databases.

- Specs: create it with
  `DATABASE_URL=postgresql:///rails_x_test_issue_<number> RAILS_ENV=test bin/rails db:prepare`,
  and set the same DATABASE_URL when you run rspec. Use it only for specs.
- QA: `DATABASE_URL=postgresql:///rails_x_dev_issue_<number>`

## Report

When you finish, tell me:

- The PR URL and its head commit
- For each acceptance criterion, the spec or check that proves it and what happened when you tried it locally
- Each review finding and what you did about it

If the user asks you directly for a change or makes a decision in your session, tell me right away, with the new
head commit. If you are blocked or the issue is ambiguous, ask me instead of guessing.
```

Tell the user which workers you started, then end your turn. Reports arrive as `[internal:message]` notifications, so do not poll. A worker that waits for a permission prompt cannot report it; if the user asks about progress, use `get_session_status`.

## 3. Check the result

When a report arrives, read the message file, then check the PR yourself with `gh pr diff` and `gh pr checks`. Do not rely on the report alone, and read the latest commit again before you describe the PR to the user, because they may have asked the worker for changes. For each acceptance criterion, find the code and the spec that cover it, and look for changes the issue did not ask for.

Send problems back to the same worker with `send_session_message`. When nothing is left, give the user the PR URL and a short summary.

Leave merging to the user. After the merge, tell the same worker to check production; do not check it yourself. Ask the user before you allow a check that changes more than the agent account's own data. Close the issue when the checks pass, or reopen it if one fails. Remove a worktree only when the user asks, and never with `force`.
