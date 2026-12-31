<!--
  Header for the minimal example README. Edit this file, then run `just docs`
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

# Minimal example

The smallest valid call to this module: one `SecureString`, whose value is made during the run and
written without storing it in state. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e minimal`, which applies the stack
then always destroys it.

A parameter in the `Standard` tier under the AWS managed key has no charge. AWS asks for 30 seconds
between deleting a parameter and making one with the same name, so wait before you run it again.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
locals {
  region = lookup(var.regions, var.loc, "eu-west-2")

  # The environment comes from the Terraform workspace (terraform.workspace), not a variable.
  password_name = "/${var.short}/${terraform.workspace}/ssmp-min/password"
}

# Made during the run and never written to state. Letters and digits only, because AWS refuses a
# value with {{ and }} in it.
ephemeral "random_password" "app" {
  length  = 40
  special = false
}

# Minimal call: one SecureString. Its value is written through a write-only argument, so it is in
# the parameter and nowhere else: not in the plan, not in the state.
module "ssm_parameter" {
  source = "../../"

  parameters = {
    (local.password_name) = {
      description      = "Password of an example application."
      value_wo_version = 1
    }
  }

  values_wo = {
    (local.password_name) = ephemeral.random_password.app.result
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
| <a name="module_ssm_parameter"></a> [ssm\_parameter](#module\_ssm\_parameter) | ../../ | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short AWS region code used in resource names (for example euw2). | `string` | `"euw2"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to AWS region names. | `map(string)` | <pre>{<br/>  "eun1": "eu-north-1",<br/>  "euw1": "eu-west-1",<br/>  "euw2": "eu-west-2",<br/>  "use1": "us-east-1"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_names"></a> [names](#output\_names) | Map of parameter name to the name in AWS. |
| <a name="output_versions"></a> [versions](#output\_versions) | Map of parameter name to the number of its version. |
<!-- END_TF_DOCS -->
