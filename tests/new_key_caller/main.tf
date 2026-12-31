# Test helper, not part of the module: a caller that makes the key in the same apply as the
# parameter, and that needs to know at plan whether it was given a policy, as
# libre-devops/iam-role/aws does. terraform_data stands in for the key, because its output is not
# known until apply. Used by tests/new_key.tftest.hcl.

terraform {
  required_version = ">= 1.17.0, < 2.0.0"

  # Declared here so that the test's mocked provider is the one used. Without it Terraform starts
  # the real provider, which looks for credentials.
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

resource "terraform_data" "key" {
  input = "arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
}

module "ssm_parameter" {
  source = "../../"

  parameters = {
    "/ldo/tst/app/password" = {
      key_id           = terraform_data.key.output
      value_wo_version = 1
    }
  }

  values_wo = {
    "/ldo/tst/app/password" = "write-only-value"
  }
}

locals {
  policies = { read = module.ssm_parameter.read_policy_json }
}

resource "terraform_data" "attached" {
  for_each = { for name, json in local.policies : name => json if json != null }

  input = each.value
}

output "attached" {
  value = { for name, policy in terraform_data.attached : name => policy.output }
}
