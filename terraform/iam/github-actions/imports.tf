import {
  to = aws_iam_role.github_deploy
  id = "rails-x-github-deploy"
}

import {
  to = aws_iam_role_policy.production_deploy
  id = "rails-x-github-deploy:RailsXProductionDeploy"
}
