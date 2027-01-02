---
name: qa
description: Try a change in the running rails-x app with agent-browser, and report PASS or FAIL for each acceptance criterion. Use after you implement something a user can see or do, when asked to check the app, and after a deploy to check production.
---

# QA

Use the app as a user would and compare what you see with each acceptance criterion. Specs passing is not a result here.

Use `agent-browser`, with your own `--session <name>` on every command, because the default session is shared with other agents. Run `agent-browser skills get core` for its commands. "Signing in to check the app" in `AGENTS.md` says how to sign in.

## 1. Write down what to check

List every acceptance criterion of the issue. If there is no issue, list what the user asked for. For each one, decide what you will do and what you expect to see before you open the app.

Add what the change could break, such as an empty list, wrong input, a visitor who is not signed in, or another user's page. Choose only what is related to the change.

## 2. Start the app

Skip this step in production.

Use your own database and a free port, because other agents run the app at the same time. `db:prepare` also adds the seed data when it creates the database.

```sh
export DATABASE_URL=postgresql:///rails_x_dev_<issue number or short name>
bin/rails db:prepare
bin/rails server -p <port> -P tmp/pids/qa.pid   # run it in the background
```

## 3. Try each criterion

Do what a user does: open pages, click, and type. Use the database or the Rails console only to prepare data that the screens cannot make, such as an old post.

After each criterion, look for errors. Each command shows a different kind, so run all of them:

```sh
agent-browser --session <name> errors                                  # JavaScript that stopped
agent-browser --session <name> console                                 # messages written to the console
agent-browser --session <name> network requests --status 400-599       # pages and files that failed to load
```

The lists keep earlier entries. Run the same commands with `--clear` (without `--status`) before the next criterion.

Locally, also look for exceptions in `log/development.log`. An error that you caused on purpose, such as 422 for wrong input, is not a problem. Report any other error, even if the screen looks right.

If you change the code because of what you find, try the affected criteria again.

## 4. Report the result

Write one row for each criterion, in the Verification section of the PR if there is one. Quote the criterion and say what you did and saw, not only that it works.

| Criterion | Result | What happened |
| --- | --- | --- |
| 編集しても投稿時刻は変わらない | PASS | 3時間前のポストを編集しても「3時間前」のままだった |

- **PASS**: you saw it in the app.
- **FAIL**: it did not match. Fix it, or report it if it is out of scope. Never leave it out.
- **NOT TRIED**: say why, and what covers it instead, such as a spec.

Take screenshots for the PR as the [pr skill](../pr/SKILL.md) says.

## 5. Clean up

Delete what you created, close the browser session, and stop the server that you started. Do not stop other servers.

## In production

Check production only after the change is deployed, and only when you were asked to.

- Use only the agent account. Create only what a check needs, and delete it right after. Do not like, repost, or follow other users' content, because they can see it.
- Ask before anything else that changes production, such as a setting or a restart.
- Do not put production screenshots, addresses, or other users' data in GitHub.
- Check that the main flow still works: sign in, create a post, and delete it.
