terraform {
  backend "s3" {
    key          = "rails-x/backup/terraform.tfstate"
    region       = "ap-northeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
