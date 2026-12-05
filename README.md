# Rails X

Ruby on Rails で作る X クローンの土台です。

## Requirements

- Ruby 3.4.1
- Rails 8.1.4
- Bundler 2.6 以上
- PostgreSQL 14 以上
- RSpec 8

データベースには PostgreSQL を使用します。Active Storage、Action Text、
Action Mailbox はまだ無効化しています。

ユーザー登録、ログイン、ログアウト、パスワード再設定には Devise を使用します。

## Setup

```sh
bundle install
bin/rails db:prepare
```

## Start

開発サーバーは Portless 経由で起動できます。初回は Node.js 24 以上と
Portless CLI を用意してください。

```sh
npm install -g portless
bin/dev
```

起動時に表示される URL をブラウザで開いてください。通常は
<https://rails-x.localhost> です。Git worktree ではブランチ名が
サブドメインに付く場合があります。初回の HTTPS 起動時に、Portless の
ローカル CA を信頼するための確認が表示されることがあります。
[Portless の公式ドキュメント](https://github.com/vercel-labs/portless)

Portless を使わずに起動する場合は、`bin/rails server` を実行して
<http://localhost:3000> を開いてください。

## Check

RuboCopはRubyファイルとERBテンプレート内のRubyコードを検査します。

```sh
bin/rails zeitwerk:check
bin/rubocop
bundle exec rspec
```

## IssueからPRまでの開発

Codex用のスキルを `.agents/skills/` に置いています。
GitHubを操作する環境では、GitHub CLI（`gh`）と対象リポジトリへの読み書き権限が必要です。

1. `grilling` で要望や設計上の判断を対話で掘り下げ、認識を合わせます。
2. `to-spec` で会話の内容を仕様にまとめ、テストで確認する範囲を人と確認してGitHub Issueを作成します。
3. 人が `implement-issue` に対象Issueを指定し、TDDでの実装、PR作成、CIとCodeRabbitへの対応を依頼します。
4. 人がPRをレビューし、マージを判断します。

依頼例は次のとおりです。

```text
$grilling ホームから本文を投稿する機能の仕様を詰めたい。本文は最大280文字。

$to-spec

$implement-issue #123
```

`to-spec` は明示的に呼び出して使います。
Issueを作成した後、人が対象Issueを指定して実装を依頼します。

## PRタイトル・コミットメッセージ

PRタイトルとコミットメッセージは、先頭に変更内容に合ったprefixを付け、
`<prefix>: <変更内容>` の形式にします。

| prefix | 用途 |
| --- | --- |
| `feat` | 機能の追加 |
| `fix` | 不具合の修正 |
| `docs` | ドキュメントの変更 |
| `refactor` | 挙動を変えないコードの整理 |
| `test` | テストの追加・修正 |
| `perf` | パフォーマンスの改善 |
| `ci` | CIの設定変更 |
| `chore` | その他の保守作業 |

コミットメッセージは本文を含めて英語で書き、件名は `Add`、`Fix`、`Update` などの命令形で簡潔に記述します。

```text
feat: Add post creation
fix: Reject empty post bodies
docs: Document the issue workflow
```

PRは `.github/pull_request_template.md` に従って作成します。
