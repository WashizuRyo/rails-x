## Project

This project is a clone of x.com built with Ruby on Rails.

## Development commands

```sh
bin/rubocop -a            # Check code style and fix what can be fixed safely
bin/rails zeitwerk:check  # Check that file names match class names so Rails can load them
bundle exec rspec         # Run the tests
```

## Signing in to check the app

Use `agent-browser`. Run `agent-browser skills get core` for its commands.

- Development: sign in at `/users/sign_in` as `1@example.test`. The password is in `db/seeds/development/user.rb`.
- Production: open <https://rails-x.washizu.link>. If the page has no ログアウト button, run `agent-browser auth login rails-x-production`. It fills in the password for you, and fails if you are already signed in. If the login is missing or no longer works, ask the user to run `script/reset-agent-password`.

`auth login` reports success even when the password is wrong, so check that the page has a ログアウト button.

- Delete everything you created when you finish.
- Never look at the production password.

## Explaining to the user

The owner of this repository is not familiar with Ruby, Rails, Terraform, AWS, and similar technologies. Explain things so that someone new to them can understand.

- When a technical term, service name, or unusual syntax first appears, briefly say what it does.
- For code and commands, explain why they are needed as well as what they do.
- When asking for a decision, say what each option changes and which one you recommend, so the owner can choose without prior knowledge.
