locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  key_name  = "kms-${var.short}-${var.loc}-${terraform.workspace}-ssmp-001"
  role_name = "role-${var.short}-${terraform.workspace}-ssmp-app"

  # The path groups the parameters of one application in one environment.
  path = "/${var.short}/${terraform.workspace}/app"
}

module "tags" {
  source  = "libre-devops/tags/aws"
  version = "~> 6.0"

  environment = "prd"
  cost_centre = "1888/67"
  owner       = "platform@example.com"

  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo

  additional_tags = {
    Application = "terraform-aws-ssm-parameter"
    ManagedBy   = "Terraform"
  }
}

# A key of your own, for the one parameter that is encrypted. It costs about a dollar a month, by
# the hour, and nothing while it waits to be deleted: 7 days, the shortest AWS allows.
module "kms" {
  source  = "libre-devops/kms-key/aws"
  version = "~> 6.0"

  region = local.region
  tags   = module.tags.tags

  kms_keys = {
    (local.key_name) = {
      description             = "Parameters of ${local.path}."
      deletion_window_in_days = 7
    }
  }
}

# A value from the caller that never touches state. Any ephemeral source does: an ephemeral
# variable, or another ephemeral resource.
ephemeral "random_password" "database" {
  length  = 40
  special = false
}

# Complete call: the settings of one application, one of them a secret under a key of your own.
module "ssm_parameter" {
  source = "../../"

  region = local.region
  tags   = module.tags.tags

  parameters = {
    # A plain setting. insecure_value is shown in plans, so that a change to it can be reviewed.
    "${local.path}/log_level" = {
      description     = "Log level of the application."
      type            = "String"
      insecure_value  = "info"
      allowed_pattern = "^(debug|info|warning|error)$"
    }

    # A list is one string with commas.
    "${local.path}/regions" = {
      description    = "Regions the application runs in."
      type           = "StringList"
      insecure_value = join(",", values(var.regions))
    }

    # A secret, given in values_wo below. Raise value_wo_version to write a new one.
    "${local.path}/database/password" = {
      description      = "Password of the application's database."
      key_id           = module.kms.arns[local.key_name]
      value_wo_version = 1
      tags             = { Component = "database" }
    }
  }

  # Ephemeral, never stored. Keyed by the same name as the entry in parameters.
  values_wo = {
    "${local.path}/database/password" = ephemeral.random_password.database.result
  }
}

# The application's role. It can read the three parameters, and decrypt the secret one with the key.
module "iam_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  roles = {
    (local.role_name) = {
      description = "Reads the parameters of ${local.path}."
      trust       = { services = ["ec2.amazonaws.com"] }

      inline_policies = {
        read-parameters = { json = module.ssm_parameter.read_policy_json }
      }
    }
  }
}
