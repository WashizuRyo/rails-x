# Rails X

Ruby on Rails で作る X クローンの土台です。

## Requirements

- Ruby 3.4.13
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

開発環境では、メールは実際には送信されません。送信したメールは `/letter_opener` で確認できます。

## AWS へのデプロイ

Terraform で作った AWS 環境に、Kamal で Rails をデプロイします。

| 項目 | 構成 |
| --- | --- |
| リージョン | 東京（`ap-northeast-1`） |
| EC2 | `t4g.small`（Arm、2 GiB）、Ubuntu 24.04、暗号化した `gp3` 8 GiB |
| ECR | `practice-terraform-rails`。コミット SHA のタグは上書き不可 |
| DB | EC2 内の PostgreSQL 16 コンテナ（Kamal の accessory）。外部には非公開 |
| 公開 | CloudFront の VPC オリジン経由。EC2 が受信するのは CloudFront からの 3000 番だけ |
| 管理用の接続 | SSH は Session Manager 経由 |
| Terraform の state | S3 の `rails-x-tfstate-<AWSアカウントID>` |
| DB のバックアップ | S3 の `rails-x-db-backups-<AWSアカウントID>`。30 日で期限切れになり、その約 7 日後に完全に削除 |

### IAM

手元で使う IAM は、AWS プロファイルで切り替えます。

| AWS プロファイル | IAM | 用途 | できること |
| --- | --- | --- | --- |
| `rails-x-admin` | ユーザー `rails-x-admin` | IAM、state バケット、バックアップ用バケットの変更 | すべての操作。MFA が必須 |
| `rails-x-terraform` | ロール `rails-x-terraform` | 手元からの Terraform の実行 | Rails 基盤と ECR、SES の送信ドメイン、`rails-x.washizu.link` の証明書と、そのドメイン以下の DNS レコードの作成・変更・削除、その state の読み書き。MFA が必須 |
| `rails-x-kamal` | ユーザー `rails-x-kamal` | 手元からのデプロイ | ECR へのイメージの公開と取得、`rails-x/production` シークレットの管理、Rails EC2 への接続。MFA が必須 |

ログインは `aws login --profile <プロファイル名>` で行います。`rails-x-terraform` はロールなので、
`rails-x-terraform-login`（ユーザー `rails-x-terraform`）でログインします。

GitHub Actions と EC2 は、次のロールを自動で使います。

| ロール | 使う場所 | できること |
| --- | --- | --- |
| `rails-x-github-deploy` | **Deploy to production** | ECR へのイメージの公開と取得、`rails-x/production` シークレットの読み取り、Rails EC2 への接続 |
| `rails-x-github-terraform-plan` | **Terraform** の `plan` | Rails 基盤と ECR、SES、DNS、証明書、その state の読み取り |
| `rails-x-github-terraform-apply` | **Terraform** の承認後の `apply` | `rails-x-terraform` ロールと同じ |
| `rails-x-ec2` | Rails EC2 | ECR からのイメージの取得、Session Manager への接続、`no-reply@rails-x.washizu.link` からのメールの送信、DB のバックアップの追加（読み取りと削除は不可） |

`rails-x-ec2` は `terraform/rails.tf`、それ以外は `terraform/iam/` で管理します。
Terraform 用のロールが変更できる IAM は、Rails EC2 用のロールとインスタンスプロファイルだけです。
作成できる証明書は `rails-x.washizu.link` 用だけですが、削除とタグの変更は `us-east-1` のすべての証明書が対象です。

### アプリのデプロイ

`main` への push の CI が成功すると、**Deploy to production** がそのコミットのイメージを
ECR に公開し、EC2 にデプロイします。`main` が先へ進んでいれば、その実行はスキップされます。
失敗したときは **Re-run failed jobs** で再実行できます。

### Terraform の変更

Rails 基盤（`terraform/`）と ECR（`terraform/bootstrap/ecr/`）は、**Terraform** ワークフローで適用します。
IAM と state バケットは、Actions が自分の権限を変更できないように、手元から `rails-x-admin` で適用します。
DB のバックアップ用バケット（`terraform/backup/`）も、Actions がバックアップを消せないように、同じ方法で適用します。

1. PR で `plan` が動くので、Summary で差分を確認します。
2. `main` にマージすると再び `plan` が動き、差分があれば承認待ちになります。
3. Summary を確認し、**Review deployments** から `terraform` を承認すると適用されます。

`apply` が失敗した場合や、`plan` から 7 日を過ぎた場合は、`main` で **Run workflow** を実行し、
新しい `plan` を承認します。

- `plan` の結果は誰でも閲覧できます。秘密情報を扱う変数や出力には `sensitive = true` を指定します。
- アプリのデプロイは Terraform の承認を待ちません。新しいインフラが必要なアプリの変更は、Terraform の適用後に別の PR でマージします。

EC2 を作り直すと、DB のデータはすべて消えます。ID と SSH ホスト鍵も変わるため、次の更新が必要です。

1. `terraform/iam/local/kamal/` と `terraform/iam/github-actions/deploy/` の `ec2_instance_id` を更新し、手元から適用します。
2. Session Manager で EC2 に接続し、`cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub` でホスト公開鍵を取得します。GitHub の `production` 環境の `KAMAL_EC2_INSTANCE_ID` と `KAMAL_SSH_HOST_KEY` を更新します。
3. 下記の接続先を設定し、`bin/kamal setup --skip-push --version <公開済みのコミットSHA>` を実行します。

EC2 から外部への通信は IPv6 だけです。コンテナからも SES に接続できるように、`bin/kamal setup` の途中で
`.kamal/hooks/docker-setup` が IPv6 対応の Docker ネットワークを作ります。

### 公開 URL

<https://rails-x.washizu.link> で公開しています。ドメイン `washizu.link` は Route 53 で購入したもので、
ホストゾーンは Terraform では管理しません。証明書は ACM が自動で更新します。

- CloudFront がキャッシュするのは `/assets/*` だけです。ログイン中のユーザーごとに内容が変わるため、ページはキャッシュしません。
- 利用者と CloudFront の間は HTTPS、CloudFront と EC2 の間は VPC 内の HTTP です。
- アクセスできるのは日本からだけです。`terraform/cloudfront.tf` の `geo_restriction` で変更できます。
- 公開を止めるときは、`terraform/cloudfront.tf` のディストリビューションの `enabled` を `false` にして適用します。
- `config/deploy.yml` の `proxy.run` の変更は、通常のデプロイでは反映されません。「手元からの操作」の接続先を設定し、`bin/kamal proxy reboot` を実行します（数秒ほど停止します）。

### メールの送信

パスワード再設定メールを、Amazon SES から `no-reply@rails-x.washizu.link` で送ります。
認証には EC2 のロールを使うため、SES 用のパスワードはありません。

メール内のリンクは `https://rails-x.washizu.link` を使います。

SES の送信先の制限を解除するまでは、SES に登録したアドレスにしか送れません。

### 手元からの操作

AWS CLI、Session Manager plugin、Terraform と、AWS プロファイル `rails-x-terraform`、
`rails-x-kamal` を使います。SSH 鍵は `~/.ssh/id_ed25519` です。
最初に、同じシェルで接続先を設定します。

```sh
account_id=$(aws --profile rails-x-terraform sts get-caller-identity --query Account --output text)
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform init \
  -backend-config="bucket=rails-x-tfstate-$account_id"

KAMAL_EC2_INSTANCE_ID=$(AWS_PROFILE=rails-x-terraform terraform -chdir=terraform output -raw ec2_instance_id) &&
  repository_url=$(AWS_PROFILE=rails-x-terraform terraform -chdir=terraform output -raw ecr_repository_url) &&
  export KAMAL_EC2_INSTANCE_ID KAMAL_ECR_REGISTRY="${repository_url%%/*}" \
    KAMAL_ECR_REPOSITORY="${repository_url#*/}" \
    KAMAL_DATABASE_BACKUP_BUCKET="rails-x-db-backups-$account_id" AWS_PROFILE=rails-x-kamal
```

ECR に公開済みのコミット SHA を指定して、再デプロイまたはロールバックします。
`rollback` は、そのコンテナが EC2 に残っている場合に使えます。なければ `deploy` を使います。

```sh
version=YOUR_PUBLISHED_COMMIT_SHA
bin/kamal deploy --skip-push --version "$version"
bin/kamal rollback "$version"
```

起動を確認するときは、ポートフォワードを開いたまま、別のターミナルで
`curl -i http://127.0.0.1:3000/up` を実行します。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_INSTANCE_ID" \
  --document-name AWS-StartPortForwardingSession \
  --parameters portNumber=3000,localPortNumber=3000
```

### 本番の DB

DB は `config/deploy.yml` の `accessories` で管理し、アプリのデプロイでは再起動しません。
データは EC2 の Docker ボリューム `rails-x-db-data` にあります。
EC2 の作り直しやディスクの故障で、データはすべて消えます。**自動のバックアップはまだない**ため、
危険なマイグレーションなどの前に、下記の手順で手動で取得します。

パスワードは、Secrets Manager の `rails-x/production` の `POSTGRES_PASSWORD` です。URL に埋め込むため、
英数字だけにします。DB の作成後にシークレットだけを変えると接続できなくなるので、DB 側も `ALTER ROLE` で変更します。

「手元からの操作」の接続先を設定してから実行します。

```sh
bin/kamal accessory boot db      # 初回の起動
bin/kamal accessory details db   # 状態の確認
bin/kamal accessory logs db      # ログの確認
bin/kamal accessory reboot db    # 設定やイメージの変更の反映（DB が一時停止します）
bin/kamal dbc                    # psql で接続
```

#### バックアップの取得

保存先のバケット名は、環境変数 `KAMAL_DATABASE_BACKUP_BUCKET` でコンテナに渡します。GitHub Actions からの
デプロイでは、GitHub の `production` 環境の同じ名前のシークレットを使います。

「手元からの操作」の接続先を設定し、次のコマンドを実行します。

```sh
bin/kamal backup
```

DB 全体のダンプを作り、最後まで読み込めることを確認してから、S3 の `rails-x-db-backups-<AWSアカウントID>` に
`manual/<UTCの日時>.dump` として保存します。成功すると、保存先とサイズが表示されます。
途中で失敗すると、コマンドもエラーで終了します。ダンプの作成か確認に失敗したときは、S3 には何も保存しません。
アップロード中の通信エラーでは、エラーになっても保存は済んでいることがあります。次のコマンドで確認できます。

```sh
account_id=$(aws --profile rails-x-admin sts get-caller-identity --query Account --output text)
aws --profile rails-x-admin s3 ls --recursive "s3://rails-x-db-backups-$account_id/"
```

- ダンプは `pg_dump` のカスタム形式です。一部のテーブルだけの復元にも使えます。
- バックアップは 30 日で期限切れになり、その約 7 日後に完全に削除されます。
- EC2 と `rails-x-kamal` には、バックアップを読み取る権限がありません。ダウンロードには `rails-x-admin` を使います。

## Check

RuboCopはRubyファイルとERBテンプレート内のRubyコードを検査します。

```sh
bin/rails zeitwerk:check
bin/rubocop
bundle exec rspec
bin/bundler-audit check --update
bin/brakeman
```

`bundler-audit` は gem の既知の脆弱性を、`brakeman` はコードの危険な書き方と Ruby の重大な脆弱性を検査します。
`brakeman` の誤検知は、理由を付けて `config/brakeman.ignore` に追加します。

ワークフローの `uses:` を変更したときは `gh actions-lock` を実行し、更新された
`.github/workflows/actions.lock` も同じ変更に含めます。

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

PRは `.github/pull_request_template.md` に従って作成します。
