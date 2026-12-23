terraform {
  backend "s3" {
    key          = "rails-x/iam/local/kamal/terraform.tfstate"
    region       = "ap-northeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
