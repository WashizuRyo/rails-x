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

ユーザー登録、ログイン、ログアウト、パスワード再設定、メールアドレスの確認には Devise を使用します。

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
| `rails-x-admin` | ユーザー `rails-x-admin` | IAM、state バケット、バックアップ用バケットと監視の変更 | すべての操作。MFA が必須 |
| `rails-x-terraform` | ロール `rails-x-terraform` | 手元からの Terraform の実行 | Rails 基盤と ECR、SES の送信ドメイン、`rails-x.washizu.link` の証明書と、そのドメイン以下の DNS レコードの作成・変更・削除、その state の読み書き。MFA が必須 |
| `rails-x-kamal` | ユーザー `rails-x-kamal` | 手元からのデプロイ | ECR へのイメージの公開と取得、`rails-x/production` シークレットの管理、Rails EC2 への接続。MFA が必須 |

ログインは `aws login --profile <プロファイル名>` で行います。`rails-x-terraform` はロールなので、
`rails-x-terraform-login`（ユーザー `rails-x-terraform`）でログインします。

Terraform は、ロールの `source_profile` に `aws login` のプロファイルを直接指定すると認証に失敗します。
`~/.aws/config` では、AWS CLI で認証情報を渡す `rails-x-terraform-source` を間に挟みます。

```ini
[profile rails-x-terraform]
region = ap-northeast-1
source_profile = rails-x-terraform-source
role_arn = arn:aws:iam::<AWSアカウントID>:role/rails-x-terraform

[profile rails-x-terraform-source]
region = ap-northeast-1
credential_process = aws configure export-credentials --profile rails-x-terraform-login --format process
```

GitHub Actions と EC2 は、次のロールを自動で使います。

| ロール | 使う場所 | できること |
| --- | --- | --- |
| `rails-x-github-deploy` | **Deploy to production** | ECR へのイメージの公開と取得、`rails-x/production` シークレットの読み取り、Rails EC2 への接続 |
| `rails-x-github-terraform-plan` | **Terraform** の `plan` | Rails 基盤と ECR、SES、DNS、証明書、その state の読み取り |
| `rails-x-github-terraform-apply` | **Terraform** の承認後の `apply` | `rails-x-terraform` ロールと同じ |
| `rails-x-ec2` | Rails EC2 | ECR からのイメージの取得、Session Manager への接続、`no-reply@rails-x.washizu.link` からのメールの送信、DB のバックアップの追加（読み取りと削除は不可）、バックアップの成功の記録 |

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
DB のバックアップ用バケットと監視（`terraform/backup/`）も、Actions がバックアップを消したり監視を止めたりできないように、同じ方法で適用します。

1. PR で `plan` が動くので、Summary で差分を確認します。
2. `main` にマージすると再び `plan` が動き、差分があれば承認待ちになります。
3. Summary を確認し、**Review deployments** から `terraform` を承認すると適用されます。

`apply` が失敗した場合や、`plan` から 7 日を過ぎた場合は、`main` で **Run workflow** を実行し、
新しい `plan` を承認します。

- `plan` の結果は誰でも閲覧できます。秘密情報を扱う変数や出力には `sensitive = true` を指定します。
- アプリのデプロイは Terraform の承認を待ちません。新しいインフラが必要なアプリの変更は、Terraform の適用後に別の PR でマージします。

EC2 を作り直すと、DB のデータはすべて消えます。バックアップのあとの書き込みも失われないように、
アプリを止めてからバックアップを取ります。`main` にマージするとアプリもデプロイされて再開するため、次の順に進めます。

1. 変更を `main` にマージし、**Deploy to production** が終わるまで待ちます。`apply` はまだ承認しません。
2. `bin/kamal app version` で動いているバージョンを控えてから、`bin/kamal app stop` でアプリを止め、`bin/kamal backup` でバックアップを取ります。DB の復元が終わるまで、`main` に何もマージしません。
3. バックアップの成功を確認してから、`apply` を承認します。中止するときは `bin/kamal app start --version <控えたバージョン>` で再開し、承認待ちの `apply` を **Reject** して、変更を `main` で取り消します。取り消さないと、次の `apply` で EC2 が作り直されます。

DB は、作り直したあとに「バックアップからの復元」の手順で戻します。ID と SSH ホスト鍵も変わるため、次の更新が必要です。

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

日次バックアップを追加する前のバージョンに戻すときは、どちらのコマンドにも `--roles web` を付けます。
そのイメージでは `backup` ロールを起動できず、付けないと失敗します。`backup` ロールは今のバージョンのまま動き続けます。
この状態で `bin/kamal app stop` を実行すると、`bin/kamal app start --version` では `web` しか再開せず、日次バックアップが止まります。
`bin/kamal app containers` で `backup` のコンテナのバージョンを調べ、
`bin/kamal app start --roles backup --version <backup のバージョン>` でも再開します。

起動を確認するときは、ポートフォワードを開いたまま、別のターミナルで
`curl -i http://127.0.0.1:3000/up` を実行します。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_INSTANCE_ID" \
  --document-name AWS-StartPortForwardingSession \
  --parameters portNumber=3000,localPortNumber=3000
```

### AI エージェントのログイン

AI エージェントは、専用のアカウントで本番にログインし、投稿などのログイン後の動作を確かめます。
特別な権限のない、普通の利用者のアカウントです。

パスワードは、AI がコマンドで操作するブラウザ [agent-browser](https://agent-browser.dev/) に、暗号化して保存します。
ログイン画面には agent-browser が入力するので、パスワードは AI との会話やログに出ません。
ただし、暗号化の鍵も同じ Mac の `~/.agent-browser/` にあるため、その Mac のファイルを読める人やプログラムは復号できます。

AI がログインする方法は `AGENTS.md` にあります。

#### アカウントの作成と、パスワードの無効化

初回は、agent-browser をインストールします。

```sh
brew install agent-browser
agent-browser install   # 操作用の Chrome をダウンロード
```

「手元からの操作」の接続先を設定し、同じシェルで次のコマンドを実行します。

```sh
script/reset-agent-password
```

アカウントのメールアドレスを聞かれるので、`+agent@` を含むアドレスを入力します。入力ミスで他の人のパスワードを変えないように、
それ以外のアドレスは拒否します。このリポジトリは公開されているため、アドレスはコードや issue に書きません。

コマンドは新しいパスワードを作り、本番のアカウントに設定して、agent-browser に保存します。アカウントがなければ作ります。

**パスワードが漏れたときも、同じコマンドを実行します。** 同じアドレスを入力すると、古いパスワードは使えなくなり、
そのアカウントでログイン中のブラウザもすべてログアウトされます。途中で失敗したときや、別の Mac で使うときも、もう一度実行します。

2 回目以降は `Changed the password of the agent account.` と表示されます。`Created the agent account.` と表示されたら、新しいアカウントが
できています。アドレスの入力ミスか、漏れた相手にアドレスを変えられたことが原因です。使わないほうのアカウントは、`bin/kamal console` で
`User.find(<ID>).destroy!` を実行して削除します。ID は、そのアカウントのページの URL `/users/<ID>` の数字です。

### 本番の DB

DB は `config/deploy.yml` の `accessories` で管理し、アプリのデプロイでは再起動しません。
データは EC2 の Docker ボリューム `rails-x-db-data` にあります。
EC2 の作り直しやディスクの故障で、データはすべて消えます。バックアップは毎日 4 時（日本時間）に自動で S3 に保存します。
毎日成功していれば、失うデータは最大で約 24 時間分です。失敗が続くと、最後に成功したバックアップより後のデータをすべて失います。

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

毎日 4 時（日本時間）に、Kamal の `backup` ロールのコンテナが自動で取得し、S3 の `daily/` に保存します。
`backup` ロールは Rails と同じイメージを使い、アプリのデプロイで一緒に更新されます。
1 回失敗しても、翌日の 4 時にまた実行します。時刻は `config/backup.crontab` で変更できます。
4 時ちょうどにデプロイすると、実行中のバックアップが中断されることがあります。その日の分は手動で取得します。

実行の結果は、コンテナのログで確認できます。ログはデプロイでコンテナが入れ替わると、古いコンテナに残ります。

```sh
bin/kamal app logs --roles backup --since 24h
```

危険なマイグレーションの前などには、手動で取得します。「手元からの操作」の接続先を設定し、次のコマンドを実行します。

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

#### バックアップの監視

毎日の自動バックアップの成功が約 26 時間記録されないと、CloudWatch のアラーム
`rails-x-db-daily-backup-missing` が SNS からメールを送ります。処理の失敗だけでなく、サーバーの停止や設定漏れにも気づけます。
手動のバックアップは記録しません。次に成功すると、解除のメールが届きます。

監視とメールの通知先は、バケットと一緒に手元から適用します。このリポジトリは公開されているため、
メールアドレスはコードに書かず、手元の `terraform/backup/terraform.tfvars` に書きます。このファイルは Git の管理から外してあり、
適用のたびに自動で読み込まれます。ファイルがないと入力を求められ、通知先が消えることはありません。

```hcl
alert_email = "YOUR_EMAIL_ADDRESS"
```

```sh
account_id=$(aws --profile rails-x-admin sts get-caller-identity --query Account --output text)
AWS_PROFILE=rails-x-admin terraform -chdir=terraform/backup init \
  -backend-config="bucket=rails-x-tfstate-$account_id"
AWS_PROFILE=rails-x-admin terraform -chdir=terraform/backup apply \
  -var="aws_account_id=$account_id"
```

`plan` ではアドレスが隠れます。変更していないのに `aws_sns_topic_subscription` が作り直しになるときは、アドレスが違うので適用しません。

初回とアドレスの変更時は、AWS から確認メールが届きます。48 時間以内にリンクを開くと、登録が完了します。
期限が切れたら、もう一度適用すると新しい確認メールが届きます。

最初の自動バックアップの成功が記録されるまで、アラームは警告状態です。その間に警告のメールが 1 通届くことがあります。
最初の成功が記録されると、解除のメールが届きます。成功しなくても新しいメールは届かないため、次の 4 時のあとに `OK` になったことを必ず確認します。

```sh
aws --profile rails-x-admin --region ap-northeast-1 cloudwatch describe-alarms \
  --alarm-names rails-x-db-daily-backup-missing --query 'MetricAlarms[0].StateValue' --output text
```

アラームのメールが届いたら、「手元からの操作」の接続先を設定して、次の順に確認します。

1. `bin/kamal app details --roles backup` で、コンテナが動いているかを確認します。動いていなければ、`bin/kamal app version --roles web` で `web` のバージョンを、`bin/kamal app containers` で `backup` のコンテナのバージョンを調べ、`bin/kamal app start --roles backup --version <backup のバージョン>` で起動します。`web` と同じバージョンのコンテナを選び、なければ（`web` だけを古いバージョンに戻したとき）最も新しいものを選びます。`backup` のコンテナが 1 つもなければ、`bin/kamal build pull --version <バージョン>` でイメージを取得し、`bin/kamal app boot --roles backup --version <バージョン>` で作り直します。バージョンには `web` と同じものを指定し、それが日次バックアップを追加する前のものなら、追加後の公開済みのバージョンを指定します。EC2 に接続できなければ、AWS のコンソールで EC2 の状態を確認します。
2. `bin/kamal app logs --roles backup --since 48h` で、失敗の原因を確認します。4 時の記録がなければ、デプロイで入れ替わった古いコンテナに残っている場合があります。`bin/kamal app containers` で古い `backup` のコンテナの ID を調べ、`bin/kamal app logs --roles backup --container-id <ID> --since 48h` で確認します。どのコンテナにもなければ、4 時にサーバーかコンテナが止まっていた可能性があります。
3. 原因を直し、`bin/kamal backup` で手動のバックアップを取ります。`web` だけを古いバージョンに戻しているときは、`--version <backup のバージョン>` を付けます。手動の成功ではアラームは解除されず、次の 4 時の自動バックアップが成功すると解除されます。

#### バックアップからの復元

本番の DB には直接上書きせず、別名の DB `rails_x_restored` に復元し、中身を確認してから使います。

**1. 準備**

「手元からの操作」の接続先を設定し、同じシェルで続けます。`db` は、手元から DB コンテナ内のコマンドを実行する関数です。

```sh
db() {
  ssh -o "ProxyCommand=bash .github/scripts/ssm-ssh-proxy %h %p ~/.ssh/id_ed25519.pub" \
    "ubuntu@$KAMAL_EC2_INSTANCE_ID" docker exec -i rails-x-db "$@"
}
```

バックアップを選び、手元にダウンロードします。EC2 には読み取りの権限がないため、`rails-x-admin` を使います。
ダンプには利用者のメールアドレスなどが含まれるので、作業が終わったら削除します。
`key` には、一覧に表示された `daily/20270101T000000Z.dump` のようなキーを指定します。

```sh
bucket="rails-x-db-backups-$(aws --profile rails-x-admin sts get-caller-identity --query Account --output text)"
aws --profile rails-x-admin s3 ls --recursive "s3://$bucket/"

key=YOUR_BACKUP_KEY
restore_dir=$(mktemp -d)
aws --profile rails-x-admin s3 cp "s3://$bucket/$key" "$restore_dir/backup.dump"
```

**2. 別名の DB に復元する**

EC2 のディスクは 8 GB です。復元中は DB 本体のほかに同じくらいの WAL も書き込まれ、ディスクがいっぱいになると
本番の DB も止まります。復元する DB のサイズの 2 倍に余裕を加えた空きがあることを、先に確認します。
サイズは、本番の DB を目安にします。データが大量に消えたあとや、EC2 を作り直して DB が空のときは目安にならないので、
別のターミナルで「復元の確認」の手順で手元に復元し、`rails_x_restored` のサイズを調べます。

```sh
echo "SELECT pg_size_pretty(pg_database_size('rails_x_production'));" | db psql -U rails_x -d postgres -At
db df -h /var/lib/postgresql/data
```

空きが足りていれば、復元します。

```sh
db createdb -U rails_x --template=template0 rails_x_restored
db pg_restore -U rails_x -d rails_x_restored --exit-on-error --single-transaction < "$restore_dir/backup.dump"
db vacuumdb -U rails_x -d rails_x_restored --analyze-only
```

全テーブルの件数を表示し、本番と見比べます。

```sh
for database in rails_x_production rails_x_restored; do
  echo "$database"
  db psql -U rails_x -d "$database" -At <<'SQL'
SELECT format('SELECT %L, count(*) FROM %I', tablename, tablename)
FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename \gexec
SQL
done
```

このあとは、必要に応じて 3 か 4 に進みます。やり直すときや、行を戻し終えたときは、
`db dropdb -U rails_x rails_x_restored` で復元した DB を削除します。
別のバックアップでやり直すときは、ダウンロードの前に、5 のコマンドで前のダンプも削除します。

**3. DB 全体を切り替える**

バックアップより後に書き込まれたデータは、切り替え後の DB には含まれません。
作業中にデプロイが動くとアプリが再開するため、実行中の CI と **Deploy to production** がないことを確認してから始め、
終わるまで `main` にマージしません。

バックアップのあとに追加されたマイグレーションは、切り替え後のアプリの起動時に実行されます。
問題のあるマイグレーションから戻すときは、また実行されないように、そのマイグレーションと、それに依存する変更を取り除いて
先に `main` にマージし、デプロイが終わるまで待ちます。

次に、動いているアプリのバージョンを調べ、表示されたコミット SHA を `version` に設定します。
指定しないと、`bin/kamal app start` は手元のコミットのバージョンを起動しようとして、アプリを再開できないことがあります。
アプリを止めたあとは何も表示されないので、控えた値を使うか、`bin/kamal app containers` で直前まで動いていたコンテナを探します。

```sh
bin/kamal app version
```

```sh
version=YOUR_RUNNING_VERSION
```

アプリを止め、DB の名前を入れ替えて、再開します。止めている間、サイトは表示できません。

```sh
bin/kamal app stop &&
  db psql -U rails_x -d postgres -v ON_ERROR_STOP=1 <<'SQL' && bin/kamal app start --version "$version"
BEGIN;
ALTER DATABASE rails_x_production RENAME TO rails_x_before_restore;
ALTER DATABASE rails_x_restored RENAME TO rails_x_production;
COMMIT;
SQL
```

「being accessed by other users」と表示されたら、入れ替えは行われず、アプリは止まったままです。`bin/kamal dbc` や
`bin/kamal console` などの接続を閉じて、同じコマンドをもう一度実行します。中止するときは `bin/kamal app start --version "$version"` で再開します。

取り消すときは、逆に入れ替えます。切り替え後にデプロイしていると動いているバージョンが変わっているので、
先に `bin/kamal app version` で調べ、`version` を設定し直します。
切り替え後に書き込まれたデータは `rails_x_restored` に残ります。

```sh
bin/kamal app stop &&
  db psql -U rails_x -d postgres -v ON_ERROR_STOP=1 <<'SQL' && bin/kamal app start --version "$version"
BEGIN;
ALTER DATABASE rails_x_production RENAME TO rails_x_restored;
ALTER DATABASE rails_x_before_restore RENAME TO rails_x_production;
COMMIT;
SQL
```

問題がないことを確認できたら、切り替え前の DB を削除します。削除すると取り消せません。

```sh
db dropdb -U rails_x rails_x_before_restore
```

**4. 必要な行だけを戻す**

消してしまった行を、復元した DB から本番の DB にコピーします。アプリは止めません。
`users`、`posts`、`likes` のように、参照される側のテーブルから順に戻します。次は投稿を戻す例です。

```sh
echo "COPY (SELECT * FROM posts WHERE id IN (1, 2)) TO STDOUT;" |
  db psql -U rails_x -d rails_x_restored -v ON_ERROR_STOP=1 > "$restore_dir/posts.tsv"
cat "$restore_dir/posts.tsv"

{ echo "COPY posts FROM STDIN;"; cat "$restore_dir/posts.tsv"; echo '\.'; } |
  db psql -U rails_x -d rails_x_production -v ON_ERROR_STOP=1
```

同じ ID の行が本番に残っていると、エラーになり 1 行も戻りません。値だけを戻したいときは、内容を見て `UPDATE` します。
バックアップのあとに列が変わったテーブルでは、`SELECT` と `COPY posts (...)` の両方に同じ列を並べます。

**5. 後片付け**

```sh
rm -r -- "$restore_dir"
```

##### EC2 を作り直したあとの復元

「Terraform の変更」の手順で EC2 を作り直し、`bin/kamal setup` まで終えると、空の DB でアプリが公開されます。
復元の前に書き込まれないように、すぐに `bin/kamal app stop` で止めます。デプロイが動くと再開するため、
復元が終わるまで `main` にマージしません。

接続先を設定し直してから、上の 1〜3 と 5 を行います。

- 3 の `version` には、`bin/kamal setup` で指定したコミット SHA を使います。
- 切り替え前の DB は、2 の件数の表示で利用者の書き込みがないことを確かめてから削除します。

##### 復元の確認

バックアップが実際に使えることを、手元の PostgreSQL 16 で確認します。PostgreSQL の更新、
バックアップの処理の変更、大きなマイグレーションなどの節目に行います。

1 の手順でダウンロードしてから、手元のコンテナを起動し、`db` をそのコンテナ用に置き換えます。

```sh
docker run -d --name rails-x-restore-test --network none -e POSTGRES_USER=rails_x -e POSTGRES_DB=rails_x_production \
  -e POSTGRES_HOST_AUTH_METHOD=trust postgres:16
db() { docker exec -i rails-x-restore-test "$@"; }
until db pg_isready -q -h 127.0.0.1 -U rails_x; do sleep 1; done
```

続けて 2 のコマンドを実行します。手元の `rails_x_production` は空なので、復元した DB の件数だけが表示されます。
復元した DB のサイズは、次のコマンドで調べます。

```sh
echo "SELECT pg_size_pretty(pg_database_size('rails_x_restored'));" | db psql -U rails_x -d postgres -At
```

**3 のコマンドは、そのまま実行しないでください。** `bin/kamal app stop` で本番のアプリが止まります。
切り替えも試すときは、`bin/kamal` を除いて `db psql` の部分だけを実行します。

全テーブルがあり、件数が妥当なことを確認したら、復元した DB とダンプを削除します。

```sh
docker rm -fv rails-x-restore-test
rm -r -- "$restore_dir"
unset -f db
```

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
