terraform {
  backend "s3" {
    key          = "rails-x/bootstrap/terraform.tfstate"
    region       = "ap-northeast-1"
    encrypt      = true
    use_lockfile = true
  }
}
