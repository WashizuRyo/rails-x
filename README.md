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
Kamal で Arm64 イメージを ECR に公開し、コミット SHA を指定して EC2 にデプロイします。
Mac から Session Manager のポートフォワードで `/up` の応答を確認します。

| 項目 | 構成 |
| --- | --- |
| AWS | 東京リージョン（`ap-northeast-1`） |
| EC2 | `t4g.small`（Arm、2 GiB）、Ubuntu 24.04、暗号化した `gp3` 12 GiB |
| ECR | `practice-terraform-rails`。`latest` のみ上書き可能（`IMMUTABLE_WITH_EXCLUSION`） |
| 接続 | EC2 のセキュリティグループに受信ルールなし。Kamal は Session Manager 経由で SSH 接続し、Kamal Proxy は EC2 上の `127.0.0.1:3000` で待ち受け |
| RDS | 検証用コードを `terraform/network.tf` と `terraform/rails.tf` にコメントアウトして保存 |

### 1. 初回セットアップ

リポジトリのルートで作業します。Mac に Ruby、Docker と Buildx、Terraform 1.11 以上、
AWS CLI 2.32 以上と [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html) を用意します。

```sh
aws --version
session-manager-plugin --version
bundle install
bin/kamal version
```

| AWS プロファイル | 用途 |
| --- | --- |
| `rails-x-terraform` | 初回構築と緊急時の、Rails 基盤と ECR の Terraform、およびその state の操作 |
| `rails-x-kamal` | IAM ユーザー `Washizu` として ECR、Secrets Manager、Session Manager を利用 |
| `default` | 初回セットアップ、Terraform 実行用 IAM、Kamal 用 IAM、GitHub Actions 用 IAM、state バケットの Terraform とその state の操作 |

#### Terraform の state を準備する

各構成は東京リージョンの `rails-x-tfstate-<AWSアカウントID>` に state を保存します。
S3 のバージョニングで過去の state を保持し、Terraform は `.tflock` で同時操作を防ぎます。
`rails-x-terraform` はこのバケット内のキーを一覧でき、Rails 基盤と ECR の state を読み書きできます。

| Terraform ディレクトリ | S3 のキー |
| --- | --- |
| `terraform/` | `rails-x/terraform.tfstate` |
| `terraform/bootstrap/ecr/` | `rails-x/bootstrap/terraform.tfstate` |
| `terraform/iam/local/terraform/` | `rails-x/iam/local/terraform/terraform.tfstate` |
| `terraform/iam/local/kamal/` | `rails-x/iam/local/kamal/terraform.tfstate` |
| `terraform/iam/github-actions/deploy/` | `rails-x/iam/github-actions/terraform.tfstate` |
| `terraform/iam/github-actions/terraform/` | `rails-x/iam/github-actions/terraform/terraform.tfstate` |
| `terraform/bootstrap/state-backend/` | `rails-x/state-backend/terraform.tfstate` |

各構成の `local.auto.tfvars` に同じ `aws_account_id` を指定します。Kamal 用 IAM と
GitHub Actions デプロイ用 IAM には Rails EC2 の `ec2_instance_id` も指定します。
state と変数ファイルは Git の管理対象外です。

```hcl
aws_account_id  = "123456789012"
ec2_instance_id = "i-0123456789abcdef0" # Kamal 用 IAM と GitHub Actions デプロイ用 IAM
```

AWS アカウントを確認し、以下のコマンドを同じシェルで実行します。`tf_init` は S3 バックエンドの
初期化に使います。既存のバケットがある場合はバケットの初回作成を省略します。

```sh
account_id=$(aws --profile default sts get-caller-identity --query Account --output text)
tf_init() {
  local directory="$1"
  shift
  terraform -chdir="$directory" init \
    -backend-config="bucket=rails-x-tfstate-$account_id" \
    -backend-config="allowed_account_ids=[\"$account_id\"]" "$@"
}
```

バケットの初回作成では、Terraform のバックエンドを一時的にローカルに上書きします。
バケットの作成だけが計画に含まれることを確認してから適用します。
成功後に上書きファイルを取り除き、バケット構成自身の state を S3 に移します。

```sh
state_backend_dir=terraform/bootstrap/state-backend
cat > "$state_backend_dir/local_override.tf" <<'EOF'
terraform {
  backend "local" {}
}
EOF

AWS_PROFILE=default terraform -chdir="$state_backend_dir" init &&
  AWS_PROFILE=default terraform -chdir="$state_backend_dir" apply &&
  rm "$state_backend_dir/local_override.tf" &&
  AWS_PROFILE=default tf_init "$state_backend_dir" -migrate-state
```

#### 既存のローカル state を移行する

別の作業ツリーも含めて、移行元がその AWS アカウントの現行 state で、移行先キーにまだ state が
存在しないことを確認します。作業中は同じ構成の `apply` を止めます。元ファイルを安全な場所に
バックアップしてから、対応するディレクトリに `terraform.tfstate` としてコピーします。

- 以前の ECR の state は `terraform/bootstrap/terraform.tfstate` にあります。移行先の構成は `terraform/bootstrap/ecr/` です。
- 旧 IAM 構成の `terraform/iam/terraform.tfstate` がある場合は、管理対象を確認して Kamal 用 IAM の `terraform/iam/local/kamal/` に引き継ぎます。
- Rails 基盤の state は `terraform/` に引き継ぎます。既存 state がない構成は S3 バックエンドを新規初期化します。

state をコピーした構成ごとに `terraform state list -state="<バックアップのパス>"` で移行元のアドレスを記録し、
`AWS_PROFILE=default tf_init "<構成ディレクトリ>" -migrate-state` を実行します。初期化後に
`AWS_PROFILE=default terraform -chdir="<構成ディレクトリ>" state list` を実行して、同じアドレスが
表示されることを確認します。既存 state がない構成の初期化では `-migrate-state` を省略します。

#### 手元用 IAM の S3 state を移行する

旧構成で管理していた AWS アカウントでは、Kamal 用と Terraform 実行用の state をそれぞれ S3 の新しいキーへ移行します。
この手順を実行する前に、作業ツリーを `terraform/iam/local/` があるリビジョンに更新します。
移行後は `terraform/iam/local/` の構成から操作し、旧ディレクトリでは `apply` を実行しないでください。
対象構成の `apply` を一時停止し、同じバケットで `rails-x/iam/<名前>/terraform.tfstate` が存在し、
表の移行先キーが空であることを確認します。移行先に現行の state がある場合は、通常の `tf_init` で接続します。
移行済みのアカウントで旧キーの設定が作業ツリーに残っている場合は、`tf_init` に `-reconfigure` を付けて切り替えます。

未移行の場合は、新しい作業ツリーで、`name=kamal` と `name=terraform` のそれぞれについて次を実行します。
実行前に `account_id` が対象の AWS アカウント ID と一致し、対象ディレクトリの `backend.tf` の `key` が表の移行先と一致することを確認します。
`-migrate-state` の確認プロンプトでコピーを承認し、前後の `state list` が一致することを確認します。

```sh
name=kamal
iam_directory="terraform/iam/local/$name"
AWS_PROFILE=default tf_init "$iam_directory" -backend-config="key=rails-x/iam/$name/terraform.tfstate" &&
  AWS_PROFILE=default terraform -chdir="$iam_directory" state list &&
  AWS_PROFILE=default tf_init "$iam_directory" -migrate-state &&
  AWS_PROFILE=default terraform -chdir="$iam_directory" state list &&
  AWS_PROFILE=default terraform -chdir="$iam_directory" plan
```

Kamal 用 IAM の `plan` は差分なしが想定です。Terraform 実行用 IAM でまだ反映されていない場合は、
`practice-terraform-rails` に対する `ecr:DescribeImages` の追加が、既存の IAM ポリシーの更新として表示されます。
その更新だけであることを確認し、次節の Terraform 実行用 IAM の `apply` を実行してから `plan` で差分がないことを確認します。

#### IAM と AWS プロファイルを用意する

手元から Terraform や Kamal を実行するための IAM は `terraform/iam/local/` 配下で管理します。

初回はバケット作成後に Terraform 実行用 IAM の差分を確認して適用します。

```sh
AWS_PROFILE=default tf_init terraform/iam/local/terraform
AWS_PROFILE=default terraform -chdir=terraform/iam/local/terraform plan
AWS_PROFILE=default terraform -chdir=terraform/iam/local/terraform apply
```

既存の `practice-terraform-rails-ec2` ロールがある環境では、Terraform 実行ロールを使い始める前に、
管理者の認証で EC2 ロールに permissions boundary を付けます。

```sh
aws --profile default iam put-role-permissions-boundary \
  --role-name practice-terraform-rails-ec2 \
  --permissions-boundary "arn:aws:iam::${account_id}:policy/rails-x-ec2-boundary"
```

AWS コンソールで IAM ユーザー `rails-x-terraform` のコンソールアクセスと MFA を設定します。
Mac の `~/.aws/config` に次のプロファイルを設定し、アカウント ID を置き換えます。

```ini
[profile rails-x-terraform-login]
region = ap-northeast-1

[profile rails-x-terraform]
region = ap-northeast-1
source_profile = rails-x-terraform-login
role_arn = arn:aws:iam::123456789012:role/rails-x-terraform

[profile rails-x-kamal]
region = ap-northeast-1
```

`rails-x-terraform-login` は IAM ユーザー `rails-x-terraform`、`rails-x-kamal` は `Washizu` でサインインします。

```sh
aws login --profile rails-x-terraform-login
aws login --profile rails-x-kamal
aws sts get-caller-identity --profile rails-x-terraform --query Arn --output text
aws sts get-caller-identity --profile rails-x-kamal --query Arn --output text
```

同じ AWS アカウントでそれぞれ `assumed-role/rails-x-terraform/` と `user/Washizu` が表示されることを確認します。
Kamal 用 IAM と state 用バケットの構成は `default` で初期化します。

```sh
AWS_PROFILE=default tf_init terraform/iam/local/kamal
AWS_PROFILE=default tf_init terraform/bootstrap/state-backend
```

EC2 には固定の SSH 鍵を登録しません。`bin/kamal` は実行のたびに一時的な SSH 鍵を作り、EC2 Instance Connect で
EC2 に登録してから接続します。この処理は `script/with-ssh-key` にあり、GitHub Actions のデプロイでも使います。

Kamal は Mac の `rails-x-kamal` プロファイルを使い、AWS Secrets Manager の
`rails-x/production` の JSON から `SECRET_KEY_BASE` を取得します。
このプロファイルのリージョンを `ap-northeast-1` に設定し、
`secretsmanager:BatchGetSecretValue` と対象シークレットへの
`secretsmanager:GetSecretValue` を許可します。

シークレットを新規に作成する場合は、`secretsmanager:CreateSecret` 権限を持つ認証で
次のコマンドを実行します。新しいキーを既存環境にデプロイすると、既存のログインセッションが無効になります。

```sh
ruby -rjson -rsecurerandom -e 'STDOUT.write(JSON.generate(SECRET_KEY_BASE: SecureRandom.hex(64)))' |
  aws secretsmanager create-secret --profile rails-x-kamal --region ap-northeast-1 \
    --name rails-x/production --secret-string file:///dev/stdin \
    --query Name --output text --no-cli-pager
```

### 2. ECR と EC2 を作る

初回の構築は手元から実行します。構築後の変更は
[GitHub Actions から適用します](#5-github-actions-で-terraform-を実行する)。

Rails EC2 は 8 GiB の gp3 ルートボリュームで常時稼働させます。
インターネットへの外向き通信には IPv6 のみを使います。
Kamal は Session Manager で SSH 接続し、IPv6 対応の ECR エンドポイントからイメージを取得します。

既存の練習環境を引き継ぐ場合は、先に前節の手順で state の移行を確認します。
別の作業ツリーでは、同じ AWS アカウントの `local.auto.tfvars` を用意して S3 バックエンドを初期化します。

```sh
AWS_PROFILE=rails-x-terraform tf_init terraform/bootstrap/ecr
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform/bootstrap/ecr plan
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform/bootstrap/ecr apply
```

初回は `practice-terraform-rails` の作成を確認して承認します。
既存の ECR では、Kamal が更新する `latest` だけが上書きでき、コミット SHA のタグは
上書きできないことを確認します。

```sh
AWS_PROFILE=rails-x-terraform tf_init terraform
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform plan
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform apply
```

新規環境の Kamal 用 IAM は、Rails EC2 を作成して `ec2_instance_id` を確認してから適用します。
EC2 を作り直した場合は ID を更新し、Kamal 用 IAM を再適用します。

```sh
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform output -raw ec2_instance_id
AWS_PROFILE=default terraform -chdir=terraform/iam/local/kamal plan
AWS_PROFILE=default terraform -chdir=terraform/iam/local/kamal apply
```

Terraform の出力から Kamal の接続先を設定します。
EC2 を作り直したときや、別のターミナルでデプロイするときも、この設定を実行します。
`AWS_PROFILE` には Session Manager の権限を持つプロファイルを指定します。以下は `rails-x-kamal` を使う例です。

```sh
KAMAL_EC2_INSTANCE_ID=$(AWS_PROFILE=rails-x-terraform terraform -chdir=terraform output -raw ec2_instance_id) &&
  repository_url=$(AWS_PROFILE=rails-x-terraform terraform -chdir=terraform output -raw ecr_repository_url) &&
  export KAMAL_EC2_INSTANCE_ID KAMAL_ECR_REGISTRY="${repository_url%%/*}" \
    KAMAL_ECR_REPOSITORY="${repository_url#*/}" AWS_PROFILE=rails-x-kamal
```

接続先が正しい EC2 であることを確認するため、SSH ホスト公開鍵も設定します。

```sh
KAMAL_SSH_HOST_KEY=$(gh variable get KAMAL_SSH_HOST_KEY --env production) && export KAMAL_SSH_HOST_KEY
```

新しい EC2 では、次の Session Manager のシェルで `cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub` を実行し、
表示された値を `KAMAL_SSH_HOST_KEY` に設定します。GitHub の変数も同じ値に更新します。

EC2 の手動管理は Session Manager のシェルを使います。初回起動直後に `TargetNotConnected` が出た場合は、
Ubuntu に同梱されている SSM Agent の登録を待ってから再実行します。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_INSTANCE_ID"
```

初回は EC2 側で `sudo cloud-init status --wait` を実行し、初期化が終わったら `exit` で Mac に戻ります。
Mac で次を実行し、Kamal が SSM 経由で SSH 接続して `ubuntu` と表示することを確認します。

```sh
bin/kamal server exec --raw 'id -un'
```

### 3. 初回デプロイと起動確認

ECR に公開済みの Arm64 イメージのコミット SHA を `version` に指定します。
初回などで対象の SHA が ECR にない場合は、対象コミットをチェックアウトし、作業ツリーをきれいにした状態で、
Mac の Docker を起動し、Kamal のビルド設定で公開します。Kamal はコミット SHA と
`latest` の両方のタグを付けます。

```sh
version=$(git rev-parse HEAD) &&
  bin/kamal build push --version "$version"
```

`bin/kamal setup` は Session Manager 経由で EC2 に接続し、Docker をセットアップして、
指定したイメージを取得・起動します。Docker の初期化には SSH ユーザーのパスワードなしの sudo が必要です。
`YOUR_PUBLISHED_COMMIT_SHA` を公開済みイメージのコミット SHA に置き換えます。

```sh
version=YOUR_PUBLISHED_COMMIT_SHA
bin/kamal setup --skip-push --version "$version"
```

Kamal Proxy は新しいコンテナの `/up` が成功してから転送先を切り替えます。
Mac から確認するには、Session Manager のポートフォワードを開きます。

```sh
aws ssm start-session --region ap-northeast-1 --target "$KAMAL_EC2_INSTANCE_ID" \
  --document-name AWS-StartPortForwardingSession \
  --parameters portNumber=3000,localPortNumber=3000
```

別のターミナルで `curl -i http://127.0.0.1:3000/up` を実行し、HTTP 200 を確認します。
起動中のコンテナやイメージタグは `bin/kamal app containers` で確認できます。

### 4. 更新とロールバック

PR と `main` への push で、**CI** が GitHub Actions の lockfile を検証してから
RuboCop と RSpec を実行します。自分でワークフローの `uses:` を変更したときは、
リポジトリルートで `gh actions-lock` を実行し、生成された
`.github/workflows/actions.lock` を同じ変更に含めます。

`main` への push の CI が成功すると、**Deploy to production** が、検証済みのコミット
SHA の Arm64 イメージを Kamal で ECR に公開し、その SHA を指定して既存の EC2 に配布します。
デプロイ開始時に `main` が先へ進んでいれば、その実行はスキップされます。

失敗したデプロイは **Deploy to production** の **Re-run failed jobs** で再実行できます。
対象 SHA が引き続き `main` の先頭にあり、同じタグのイメージが ECR にあれば、
そのイメージを再利用します。

GitHub の `production` 環境は `main` のみに制限します。環境の変数には
`KAMAL_EC2_INSTANCE_ID`、`KAMAL_ECR_REPOSITORY`、
`KAMAL_SSH_HOST_KEY`（信頼できる経路で取得した EC2 の SSH ホスト公開鍵）を
設定します。AWS アカウント ID はログで伏せるため、リポジトリの Actions secrets に
`AWS_ACCOUNT_ID` として登録します。Actions は OIDC で IAM ロールを引き受け、EC2 Instance Connect
の一時鍵を使って Session Manager 経由で SSH 接続します。
`KAMAL_ECR_REPOSITORY` には Terraform が作成した ECR リポジトリの名前
（現在は `practice-terraform-rails`）を指定します。

デプロイ用ロールと権限は `terraform/iam/github-actions/deploy/` で管理します。
この構成では、アカウントに登録済みの GitHub OIDC プロバイダーを参照します。
`ec2_instance_id` には GitHub の `KAMAL_EC2_INSTANCE_ID` と同じ値を指定します。
上記の S3 初期化と同じシェルで、管理用の AWS プロファイルから実行します。

```sh
AWS_PROFILE=default tf_init terraform/iam/github-actions/deploy
AWS_PROFILE=default terraform -chdir=terraform/iam/github-actions/deploy plan
AWS_PROFILE=default terraform -chdir=terraform/iam/github-actions/deploy apply
```

既存のロールとポリシーは、この構成の S3 state に取り込み済みです。

手元から再デプロイする場合は、ECR に公開済みのコミット SHA を指定します。
対象の SHA が未公開なら、初回デプロイと同じ手順で SHA タグのイメージを公開します。

```sh
version=YOUR_PUBLISHED_COMMIT_SHA
bin/kamal deploy --skip-push --version "$version"
```

戻したいコンテナが EC2 に残っていれば、`bin/kamal rollback "$version"` で切り戻せます。
コンテナが削除済みなら、ECR に残っているタグを `--skip-push` で再デプロイします。
更新後と切り戻し後は、Session Manager のポートフォワード経由で `/up` を確認します。

### 5. GitHub Actions で Terraform を実行する

Rails 基盤（`terraform/`）と ECR（`terraform/bootstrap/ecr/`）の変更は、**Terraform** ワークフローで適用します。
IAM と state バケットの構成は、Actions が自分の権限や state の保存先を変更できないように、手元から適用します。

1. PR を作ると `plan` が動きます。実行結果の Summary で差分を確認します。フォークと Dependabot の PR では動きません。
2. `main` にマージすると、もう一度 `plan` が動きます。差分がなければここで終わります。
3. 差分があれば承認待ちになります。Summary を確認し、**Review deployments** から `terraform` を承認します。
4. 承認した `plan` が、ECR、Rails 基盤の順にそのまま適用されます。

リソースの削除や作り直しを含む場合は、Summary の先頭に警告と対象のリソースが表示されます。
`plan` の結果は誰でも閲覧できるため、秘密情報を扱う変数や出力には `sensitive = true` を指定します。

アプリのデプロイは Terraform の承認を待ちません。新しいインフラが必要なアプリの変更は、
Terraform の PR を適用してから別の PR でマージします。

承認前に `main` の Terraform がさらに変更された場合、古い実行の `apply` は失敗します。最新の実行を承認してください。
`apply` が途中で失敗した場合や、`plan` ファイルの保存期限の 7 日を過ぎた場合は、**Actions** の **Terraform** から
**Run workflow** を `main` で実行し、新しい `plan` を確認して承認します。

#### 初回設定

先に GitHub に `terraform` 環境を作り、**Required reviewers** に承認者を追加して、デプロイできるブランチを `main` のみに制限します。
**Prevent self-review** は、1 人で運用する場合は無効にします。

次に、Terraform 用のロールと権限を管理する `terraform/iam/github-actions/terraform/` を適用し、
`rails-x-github-terraform-plan` と `rails-x-github-terraform-apply` のロールを作ります。`plan` 用は読み取り専用で、`apply` 用は
GitHub の `terraform` 環境のジョブだけが引き受けられます。
承認と `main` への限定は環境の設定だけで効くため、環境を保護する前にロールを作らないでください。
S3 初期化と同じシェルで、管理用の AWS プロファイルから実行します。

```sh
AWS_PROFILE=default tf_init terraform/iam/github-actions/terraform
AWS_PROFILE=default terraform -chdir=terraform/iam/github-actions/terraform plan
AWS_PROFILE=default terraform -chdir=terraform/iam/github-actions/terraform apply
```

リポジトリの Actions secrets に次の値を登録します。ログで伏せるため、変数ではなく secrets を使います。

| secret | 値 |
| --- | --- |
| `AWS_ACCOUNT_ID` | AWS アカウント ID |
| `TERRAFORM_SSH_PUBLIC_KEY` | 以前 EC2 に登録していた SSH 公開鍵。キーペアの削除を適用するまで、ログと Summary で伏せるために残す |
| `TERRAFORM_PLAN_PASSPHRASE` | `plan` ファイルの暗号化に使うランダムな文字列（`openssl rand -hex 32` などで生成） |

#### EC2 を作り直した場合

インスタンス ID と SSH ホスト鍵が変わるため、`apply` の後に次の作業が必要です。

1. Kamal 用 IAM と GitHub Actions デプロイ用 IAM の `ec2_instance_id` を更新し、手元から適用する。
2. GitHub の `production` 環境の `KAMAL_EC2_INSTANCE_ID` と `KAMAL_SSH_HOST_KEY` を更新する。
3. [初回デプロイと起動確認](#3-初回デプロイと起動確認)の手順で Kamal をセットアップする。

#### 手元から適用する場合

Actions を使えない緊急時は、`rails-x-terraform` で[ECR と EC2 を作る](#2-ecr-と-ec2-を作る)のコマンドを実行します。
state のロックは Actions と共通です。適用した変更は `main` にも反映します。

### 6. RDS の検証と練習環境の片付け

RDS を検証するときは、`terraform/network.tf` と `terraform/rails.tf` の RDS 関連ブロックを戻し、
管理者パスワードを `TF_VAR_rds_admin_password` で渡します。
`rds_admin_profile` に、RDS と、この Terraform 構成に含まれる既存の EC2・VPC・IAM リソースの
読み取りと変更、ECR リポジトリの参照、および Rails 基盤の S3 state とロックを操作する権限を持つ AWS プロファイル名を指定します。
認証先のアカウント ID を確認してから実行します。

```sh
rds_admin_profile=YOUR_RDS_ADMIN_PROFILE
aws sts get-caller-identity --profile "$rds_admin_profile" --query Account --output text
AWS_PROFILE="$rds_admin_profile" terraform -chdir=terraform plan
AWS_PROFILE="$rds_admin_profile" terraform -chdir=terraform apply
```

Rails の DB 接続には、接続情報と証明書を準備します。`DATABASE_URL` の取得方法を
`.kamal/secrets` に設定し、`config/deploy.yml` の `env.secret` に `DATABASE_URL` を追加します。
`DATABASE_URL` を設定した場合は、コンテナ起動時に `bin/docker-entrypoint` が `db:prepare` を実行します。

練習環境を片付けるときは、削除対象を確認してから実行します。RDS を作成した場合は、作成時と
同じ変数と AWS プロファイルを使って、RDS と EC2 などをまとめて削除します。

```sh
AWS_PROFILE="$rds_admin_profile" terraform -chdir=terraform plan -destroy
AWS_PROFILE="$rds_admin_profile" terraform -chdir=terraform destroy
```

RDS を作成していない練習環境では `rails-x-terraform` を使います。ECR と公開済みイメージは次回も使えます。

```sh
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform plan -destroy
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform destroy
```

ECR も不要になった場合は、EC2 側を削除したあとに ECR 内のイメージを片付け、
削除対象を確認してから ECR を削除します。

```sh
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform/bootstrap/ecr plan -destroy
AWS_PROFILE=rails-x-terraform terraform -chdir=terraform/bootstrap/ecr destroy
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
