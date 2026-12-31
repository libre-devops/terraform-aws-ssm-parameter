<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

The settings of one application under `/<short>/<workspace>/app/`: a plain `String`, a `StringList`,
and a `SecureString` under a key of your own whose value never touches state. The role of the
application, for EC2, can read the three of them and nothing else. The environment comes from the
Terraform workspace (`terraform.workspace`), not a variable. Run it with `just e2e complete`, which
applies the stack then always destroys it.

The parameters and the role have no charge. The KMS key costs about a dollar a month, by the hour,
and stays pending deletion for 7 days after a destroy, which costs nothing. AWS asks for 30 seconds
between deleting a parameter and making one with the same name, so wait before you run it again.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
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
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.59.0, < 7.0.0 |
| <a name="requirement_random"></a> [random](#requirement\_random) | >= 3.7.0, < 4.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_iam_role"></a> [iam\_role](#module\_iam\_role) | libre-devops/iam-role/aws | ~> 6.0 |
| <a name="module_kms"></a> [kms](#module\_kms) | libre-devops/kms-key/aws | ~> 6.0 |
| <a name="module_ssm_parameter"></a> [ssm\_parameter](#module\_ssm\_parameter) | ../../ | n/a |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/aws | ~> 6.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_names"></a> [names](#output\_names) | Map of parameter name to the name in AWS. |
| <a name="output_role_names"></a> [role\_names](#output\_role\_names) | Map of role name to the name of the role in AWS. |
| <a name="output_types"></a> [types](#output\_types) | Map of parameter name to its type. |
| <a name="output_versions"></a> [versions](#output\_versions) | Map of parameter name to the number of its version. |
<!-- END_TF_DOCS -->
