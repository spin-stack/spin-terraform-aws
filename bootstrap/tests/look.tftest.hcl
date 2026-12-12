# The role that looks for unused images reads, and only a job of the prune environment on main has it.

provider "aws" {
  region                      = "us-east-2"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_requesting_account_id  = true
  skip_metadata_api_check     = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "123456789012" }
}

override_resource {
  target = aws_iam_openid_connect_provider.publish
  values = { arn = "arn:aws:iam::123456789012:oidc-provider/token.actions.githubusercontent.com" }
}

variables {
  region           = "us-east-2"
  image_publishers = { "spin-stack/ami" = "repo:spin-stack/ami" }
  publish_regions  = ["us-east-1"]
}

run "the_look_only_reads" {
  command = plan

  assert {
    condition     = aws_iam_role.look["spin-stack-ami"].name == "spin-stack-ami-look"
    error_message = "the role is not the one spin-stack/ami's prune.yml assumes"
  }

  assert {
    condition     = alltrue([for s in data.aws_iam_policy_document.look.statement : alltrue([for a in s.actions : startswith(a, "ec2:Describe")])])
    error_message = "the look may do more than describe"
  }

  assert {
    condition = anytrue([for c in data.aws_iam_policy_document.look_trust["spin-stack-ami"].statement[0].condition :
    c.values == tolist(["repo:spin-stack/ami:environment:prune:ref:refs/heads/main"])])
    error_message = "the role is assumed by something other than the prune environment on main"
  }
}
