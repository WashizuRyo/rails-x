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

## AWS へのデプロイ

Terraform で AWS に学習用の環境を作り、Kamal で Rails をデプロイします。
Kamal が Mac で Arm64 イメージをビルドし、ECR に公開して EC2 で起動します。
Mac から Session Manager のポートフォワードで `/up` の応答を確認します。

| 項目 | 構成 |
| --- | --- |
| AWS | 東京リージョン（`ap-northeast-1`） |
| EC2 | `t4g.small`（Arm、2 GiB）、Ubuntu 24.04、暗号化した `gp3` 12 GiB |
| ECR | `practice-terraform-rails`。上書きできるタグは `latest` のみ |
| 接続 | EC2 のセキュリティグループに受信ルールなし。Kamal は Session Manager 経由で SSH 接続し、Kamal Proxy は EC2 上の `127.0.0.1:3000` で待ち受け |
| RDS | 検証用コードを `terraform/network.tf` と `terraform/rails.tf` にコメントアウトして保存 |

### 1. 初回セットアップ

リポジトリのルートで作業します。Mac に Ruby、Docker と Buildx、Terraform 1.11 以上、
AWS CLI v2 と [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) を用意します。

```sh
aws --version
session-manager-plugin --version
aws sts get-caller-identity --query Account --output text
aws sts get-caller-identity --profile practice-terraform --query Account --output text
bundle install
bin/kamal version
```

Terraform を実行する AWS 認証には、この環境の ECR、EC2、VPC、EC2 用 IAM リソースを管理する権限が必要です。
名前付きプロファイルで Terraform を実行する場合は、その管理用プロファイルを `AWS_PROFILE` に指定します。
Kamal の [ECR 認証設定](.kamal/secrets) は Mac の `practice-terraform` プロファイルを明示的に使います。
このプロファイルには、イメージをビルドしてデプロイする場合は push と pull の権限が、
公開済みタグを `--skip-push` で配布する場合は pull の権限が必要です。
両方の `get-caller-identity` で同じデプロイ先アカウント ID を確認します。

Session Manager を使う Mac 側の IAM ユーザーまたはロールに、対象の EC2 と接続に使う
セッションドキュメント（`SSM-SessionManagerRunShell`、`AWS-StartSSHSession`、
`AWS-StartPortForwardingSession`）への `ssm:StartSession` を許可します。自分のセッションには
`ssmmessages:OpenDataChannel` と `ssm:TerminateSession` を許可します。
[Session Manager の IAM ポリシー例](https://docs.aws.amazon.com/systems-manager/latest/userguide/getting-started-restrict-access-quickstart.html)

`terraform/bootstrap/local.auto.tfvars` にデプロイ先の AWS アカウント ID を設定します。

```hcl
aws_account_id = "123456789012"
```

`terraform/local.auto.tfvars` に、同じアカウント ID を設定します。

```hcl
aws_account_id = "123456789012"
```

Terraform は Kamal 用の SSH 公開鍵を `~/.ssh/id_ed25519.pub` から読み込みます。
パスフレーズ付きの鍵は、先に `ssh-add ~/.ssh/id_ed25519` で登録します。

Kamal は Mac の `practice-terraform` プロファイルを使い、AWS Secrets Manager の
`rails-x/production/secret-key-base` から `SECRET_KEY_BASE` を取得します。
このプロファイルのリージョンを `ap-northeast-1` に設定し、
`secretsmanager:BatchGetSecretValue` と対象シークレットへの
`secretsmanager:GetSecretValue` を許可します。

シークレットを新規に作成する場合は、`secretsmanager:CreateSecret` 権限を持つ認証で
次のコマンドを実行します。新しいキーを既存環境にデプロイすると、既存のログインセッションが無効になります。

```sh
ruby -rjson -rsecurerandom -e 'STDOUT.write(JSON.generate(SECRET_KEY_BASE: SecureRandom.hex(64)))' |
  aws secretsmanager create-secret --profile practice-terraform --region ap-northeast-1 \
    --name rails-x/production/secret-key-base --secret-string file:///dev/stdin \
    --query Name --output text --no-cli-pager
```

### 2. ECR と EC2 を作る

既存の練習環境を別リポジトリや作業ツリーから引き継ぐ場合は、先にその環境の Terraform state と
`local.auto.tfvars` を引き継ぎ、以後は片方の作業ディレクトリから管理します。
ECR の state は `terraform/bootstrap/terraform.tfstate`、EC2 などの state は
`terraform/terraform.tfstate` に保存されます。state と変数ファイルは Git の管理対象外です。

既存のデプロイ用 IAM ユーザー `Washizu` とそのポリシーは `terraform/iam` から管理します。
Mac の `practice-terraform` は、このユーザーで `aws login` するためのローカルプロファイル名です。
IAM の操作には、同じアカウントで IAM を管理できるプロファイルを使います。
`terraform/iam/local.auto.tfvars` に IAM ユーザーの所属アカウント ID を設定します。
別の作業ディレクトリで管理を引き継ぐ場合は、既存の IAM state も引き継ぎます。
IAM の state は `terraform/iam/terraform.tfstate` です。
インラインポリシーは、同じアカウントの ECR リポジトリ `practice-terraform-rails` を対象にします。

```sh
./terraform/bootstrap/create_ecr.sh
```

スクリプトが ECR 用の Terraform を初期化し、適用前に差分を表示します。
初回は `practice-terraform-rails` の作成を確認して承認します。
すでに ECR を管理している場合も、`latest` の上書きを許可する設定が反映されているか確認します。

```sh
terraform -chdir=terraform init
terraform -chdir=terraform plan
terraform -chdir=terraform apply
```

Terraform の出力から Kamal の接続先を設定します。
EC2 を作り直したときや、別のターミナルでデプロイするときも、この設定を実行します。
`AWS_PROFILE` には Session Manager の権限を持つプロファイルを指定します。以下は `practice-terraform` を使う例です。

```sh
KAMAL_EC2_HOST=$(terraform -chdir=terraform output -raw ec2_instance_id) &&
  repository_url=$(terraform -chdir=terraform output -raw ecr_repository_url) &&
  export KAMAL_EC2_HOST KAMAL_ECR_REGISTRY="${repository_url%%/*}" AWS_PROFILE=practice-terraform
```

EC2 の手動管理は Session Manager のシェルを使います。初回起動直後に `TargetNotConnected` が出た場合は、
Ubuntu に同梱されている SSM Agent の登録を待ってから再実行します。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_HOST"
```

初回は EC2 側で `sudo cloud-init status --wait` を実行し、初期化が終わったら `exit` で Mac に戻ります。
Mac で次を実行し、Kamal が SSM 経由で SSH 接続して `ubuntu` と表示することを確認します。

```sh
bin/kamal server exec --raw 'id -un'
```

### 3. 初回デプロイと起動確認

Mac で Docker を起動し、デプロイするコードをコミットした状態で実行します。
`bin/kamal setup` が、Docker が未導入の EC2 に Session Manager 経由で SSH 接続して Docker をセットアップし、
イメージをビルド、公開、起動します。Docker の初期化には SSH ユーザーのパスワードなしの sudo が必要です。

```sh
bin/kamal setup
```

すでに公開したイメージを新しい EC2 に配布する場合は、タグを指定してビルドと push を省けます。
`version` は ECR に存在するタグに置き換えます。

```sh
version=YOUR_PUBLISHED_TAG
bin/kamal setup --skip-push --version "$version"
```

Kamal Proxy は新しいコンテナの `/up` が成功してから転送先を切り替えます。
Mac から確認するには、Session Manager のポートフォワードを開きます。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_HOST" \
  --document-name AWS-StartPortForwardingSession \
  --parameters portNumber=3000,localPortNumber=3000
```

別のターミナルで `curl -i http://127.0.0.1:3000/up` を実行し、HTTP 200 を確認します。
起動中のコンテナやイメージタグは `bin/kamal app containers` で確認できます。

### 4. 更新とロールバック

更新時は、デプロイするコードをコミットしてから実行します。
Kamal は Git のコミットに対応するタグでイメージをビルドして公開します。
同じタグがすでに ECR にある場合は、公開済みイメージを使う手順に進みます。

```sh
bin/kamal deploy
```

公開済みタグの再デプロイや、以前のコンテナへの切り戻しには、対象のタグを指定します。

```sh
version=YOUR_PUBLISHED_TAG
bin/kamal deploy --skip-push --version "$version"
```

戻したいコンテナが EC2 に残っていれば、`bin/kamal rollback "$version"` で切り戻せます。
コンテナが削除済みなら、ECR に残っているタグを `--skip-push` で再デプロイします。
更新後と切り戻し後は、Session Manager のポートフォワード経由で `/up` を確認します。

### 5. RDS の検証と練習環境の片付け

RDS を検証するときは、`terraform/network.tf` と `terraform/rails.tf` の RDS 関連ブロックを戻し、
管理者パスワードを `TF_VAR_rds_admin_password` で渡します。
Rails の DB 接続には、接続情報と証明書を準備します。`DATABASE_URL` の取得方法を
`.kamal/secrets` に設定し、`config/deploy.yml` の `env.secret` に `DATABASE_URL` を追加します。
`DATABASE_URL` を設定した場合は、コンテナ起動時に `bin/docker-entrypoint` が `db:prepare` を実行します。

練習を終えたら、削除対象を確認して EC2 などを削除します。ECR と公開済みイメージは次回も使えます。

```sh
terraform -chdir=terraform plan -destroy
terraform -chdir=terraform destroy
```

ECR も不要になった場合は、EC2 側を削除したあとに ECR 内のイメージを片付け、
削除対象を確認してから ECR を削除します。

```sh
terraform -chdir=terraform/bootstrap plan -destroy
terraform -chdir=terraform/bootstrap destroy
```

## Check

RuboCopはRubyファイルとERBテンプレート内のRubyコードを検査します。

```sh
bin/rails zeitwerk:check
bin/rubocop
bundle exec rspec
```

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
