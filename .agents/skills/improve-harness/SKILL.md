---
name: improve-harness
description: Analyze a past session's PRs, commits, and user feedback, and turn what went wrong into lint rules, skills, or AGENTS.md.
argument-hint: "[session ID, worktree path, or PR]"
disable-model-invocation: true
---

# Improve the harness

Find what the user had to correct in a session, and change the harness so that they do not have to say it again. The harness is the lint rules, the skills, and `AGENTS.md`.

Do not change anything until the user approves the proposals.

## 1. Collect the evidence

Use the session the user named, or this one if they named none. Include the sessions it delegated work to, because the user may have given feedback there.

- **User feedback**: list what the user typed with the script below. Read the surrounding conversation when a message is unclear.

  ```sh
  ruby .agents/skills/improve-harness/scripts/user_messages.rb <Claude session ID | worktree path | .jsonl file>
  ```

  An agent-console session ID is not a Claude session ID. Use the path of its worktree instead. In a delegated session, the first message is the coordinator's prompt, not the user's.
- **Commits added after the first version of a PR**: compare each with the version before it. These show what the user or a reviewer wanted to be different.
- **PRs**: review comments, failed checks, PRs closed without merging, and follow-up PRs that fix an earlier one.

Look for corrections, requests repeated across tasks, work that was redone, and questions the user had to ask several times. Transcripts can contain private data. Do not copy them into the repository or a PR.

## 2. Find the cause

Write one line for each problem: what happened, the evidence (a quote or a commit), and why the harness allowed it. Merge problems with the same cause.

Check the existing lint rules, skills, and `AGENTS.md` first. If a rule already covers the problem, find out why it did not work, such as being vague or never loaded, and fix that instead of adding another.

Drop a problem if it is unlikely to happen again. Say what you dropped and why.

## 3. Choose the strongest place

Try the places in this order, and move to the next only if you can say why this one does not work.

1. **Lint**: a tool can decide it from the code alone, with few false positives. It always runs and stops the merge. Look for an existing RuboCop cop before writing one in `config/rubocop`.
2. **Skill**: it needs judgment and belongs to one kind of work, such as writing tests or opening a PR. It is read only when the skill is used.
3. **AGENTS.md**: it needs judgment and applies to all work. Every session reads it, so keep it short.

A problem can be split: lint the part a tool can decide, and put the rest in a skill. When lint covers a rule, remove that rule from the skills and `AGENTS.md`.

Test each lint idea before you propose it:

- It reports the code from before the correction.
- It does not report the corrected code.
- Run it on the whole repository, and report the number of offenses and false positives.

## 4. Propose

Show the user a table, with the most useful change first: the problem and its evidence, the change, the place, and why a stronger place does not work. For lint, add the test results and what becomes impossible to write. List what you dropped.

Ask which ones to apply. If a proposal depends on a policy that only the user can decide, give the options and your recommendation.

## 5. Apply

Apply only what was approved, on a new branch. Write rules as short as possible, and prefer real before and after examples from the session over explanations. Run the checks in `AGENTS.md`, and open a PR with the pr skill.
