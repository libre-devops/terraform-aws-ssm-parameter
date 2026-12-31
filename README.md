<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform AWS SSM Parameter

Systems Manager Parameter Store parameters keyed by name: encrypted and free by default, with the IAM policy for whoever reads them.

[![CI](https://github.com/libre-devops/terraform-aws-ssm-parameter/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-aws-ssm-parameter/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-aws-ssm-parameter?sort=semver&label=release)](https://github.com/libre-devops/terraform-aws-ssm-parameter/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-aws-ssm-parameter)](./LICENSE)

---

## Overview

Parameter Store keeps settings and secrets as single values with a name. There is no store to create
first: a parameter stands on its own in an account and Region. The key of the `parameters` map is
the parameter's name, and a path in it (`/ldo/dev/app/log_level`) is what groups parameters. Each
parameter is built with these defaults:

| Setting | Default | Why |
|---------|---------|-----|
| `type` | `SecureString` | The value is encrypted at rest unless you say that it is plain. |
| `key_id` | unset: the AWS managed key `alias/aws/ssm` | It has no monthly charge. Give a key of your own to decide who can decrypt. |
| `tier` | `Standard` | No charge for the parameter. `Advanced` is charged, and `Intelligent-Tiering` can be. |
| `data_type` | `text` | AWS does not check the value. |
| `overwrite` | false | Terraform refuses to take over a parameter that exists already. |

Each default can be changed for a parameter, and the module warns at plan when a value is not
encrypted, is kept in state or can be charged for.

The outputs are maps by parameter name. `arns` is what other modules take as the parameter;
`names`, `types` and `versions` describe the parameters, and `parameters` holds the whole of each
one and is sensitive. `read_policy_json` and `read_policy_json_by_parameter` say
[who can read them](#who-can-read-the-parameters).

### Values

Each parameter takes its value from one place:

| Input | For | Stored in state | Shown in plans |
|-------|-----|-----------------|----------------|
| `values_wo`, an ephemeral variable, with `value_wo_version` on the parameter | secrets | no | no |
| `value` | a secret that is in state already | yes | no |
| `insecure_value` | `String` and `StringList` | yes | yes |

Terraform cannot see a write-only value change, so raise `value_wo_version` to write it again. Raise
it with any other change to that parameter too, apart from its tags. The provider sends the value
with every change and has a write-only one only when the version goes up:
[without that the apply fails](https://github.com/hashicorp/terraform-provider-aws/issues/50182)
and nothing is changed.

A value cannot be empty, and AWS refuses one with `{{ }}` in it. Only the value is encrypted, so put
nothing secret in a name, a description or a tag. For a secret that has to rotate or be copied to
another Region, use
[terraform-aws-secrets-manager-secret](https://github.com/libre-devops/terraform-aws-secrets-manager-secret).

### Who can read the parameters

`read_policy_json` is an IAM policy that lets its holder read every parameter of the module call and
nothing else. Give it to a role as an inline policy, as in [Usage](#usage).
`read_policy_json_by_parameter` has a policy for each parameter, for a reader that needs one value.

- It allows `ssm:GetParameter`, `ssm:GetParameters` and `ssm:GetParameterHistory` on the parameters.
  The history holds earlier values too.
- For each key of your own it allows `kms:Decrypt`, through Parameter Store only. The key's policy has
  to leave access to IAM, as that of
  [terraform-aws-kms-key](https://github.com/libre-devops/terraform-aws-kms-key) does. The AWS managed
  key needs no statement: it [lets every identity in the account decrypt](https://docs.aws.amazon.com/systems-manager/latest/userguide/ps-restrict-decryption.html).
- It leaves out `ssm:GetParametersByPath`. AWS checks that action
  [against the path that is asked for](https://docs.aws.amazon.com/systems-manager/latest/userguide/ps-retrieval-authorization.html),
  not against the parameters it returns, so it would give everything below the path, whoever made it.
  `GetParameters` reads up to 10 names in one call.
- A role takes [10,240 characters](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_iam-quotas.html)
  of inline policy. Split a long list of parameters over more than one module call.

`key_id` takes a key's ARN or id and refuses an alias, because
[an IAM policy cannot name a key by its alias](https://docs.aws.amazon.com/kms/latest/developerguide/alias-authorization.html).
Whoever runs Terraform needs `kms:Decrypt` on the key as well: the provider
[reads the value back](https://github.com/hashicorp/terraform-provider-aws/issues/42849), a write-only
one included, which it does not store.

### Names

- Letters, digits and `_` `.` `-`, with a slash between levels. A name with a path begins with a slash
  and has at most 15 levels.
- The first level cannot begin with `aws` or `ssm`, in upper or lower case.
- At most 1011 characters, and the part of the ARN before the name counts:
  `arn:aws:ssm:eu-west-2:111122223333:parameter/` is 45.
- `log_level` and `/log_level` are the same name to AWS.

These are in [Parameter name constraints](https://docs.aws.amazon.com/systems-manager/latest/userguide/what-is-a-parameter.html#sysman-parameter-name-constraints),
and the module checks them at plan.

### Tiers and cost

| Tier | Value | Parameters in an account and Region | Charge |
|------|-------|-------------------------------------|--------|
| `Standard` | up to 4 KB | 10,000 | none, unless the account turns on higher throughput |
| `Advanced` | up to 8 KB | 100,000 | $0.05 a month each, and $0.05 for every 10,000 API interactions |

`Intelligent-Tiering` makes a parameter `Advanced` only when it has to be. Going back from `Advanced`
to `Standard` replaces the parameter. Only an `Advanced` parameter can be shared with another
account. Parameter policies, such as an expiry date, are not in this module: the provider has no
argument for them. See
[Choosing parameter tiers](https://docs.aws.amazon.com/systems-manager/latest/userguide/parameter-store-advanced-parameters.html)
and [AWS Systems Manager pricing](https://aws.amazon.com/systems-manager/pricing/). A key of your own
is charged as any KMS key.

### Deleting a parameter

A parameter is deleted at once, with [every version of it](https://docs.aws.amazon.com/systems-manager/latest/userguide/deleting-parameters.html)
and no way back. Wait [30 seconds](https://docs.aws.amazon.com/systems-manager/latest/userguide/param-create-cli.html)
before you make one with the same name.

## Azure equivalent

| Azure | AWS | Notes |
|-------|-----|-------|
| Azure App Configuration key-value | Parameter Store `String` or `StringList` parameter | App Configuration has a store to create first, which holds the access model and the network rules. A parameter stands on its own in the account and Region. |
| Azure Key Vault secret | Parameter Store `SecureString`, or an AWS Secrets Manager secret | Secrets Manager adds rotation and copies in other Regions: see [terraform-aws-secrets-manager-secret](https://github.com/libre-devops/terraform-aws-secrets-manager-secret). For Azure, see [terraform-azurerm-key-vault-secrets](https://github.com/libre-devops/terraform-azurerm-key-vault-secrets). |
| App Configuration Key Vault reference | A parameter name that points at a Secrets Manager secret (`/aws/reference/secretsmanager/<name>`) | Read only: there is no parameter to create. Not in this module. |
| App Configuration feature flag | AWS AppConfig | Not in this module. |
| App Configuration Data Reader role assignment | An IAM policy on the reader's role | `read_policy_json` and `read_policy_json_by_parameter`. |
| App Configuration label | None | A level in the path does the same job. |

Libre DevOps Azure module: [terraform-azurerm-app-configuration](https://github.com/libre-devops/terraform-azurerm-app-configuration).

## Usage

```hcl
module "ssm_parameter" {
  source  = "libre-devops/ssm-parameter/aws"
  version = "~> 6.0"

  tags = module.tags.tags

  parameters = {
    "/ldo/dev/app/log_level" = {
      description    = "Log level of the application."
      type           = "String"
      insecure_value = "info"
    }

    "/ldo/dev/app/database/password" = {
      description      = "Password of the application's database."
      key_id           = module.kms.arns[local.key_name]
      value_wo_version = 1
    }
  }

  # Ephemeral: used during the run, never stored.
  values_wo = {
    "/ldo/dev/app/database/password" = ephemeral.random_password.database.result
  }
}

# The application's role can read these two parameters and no others.
module "iam_role" {
  source  = "libre-devops/iam-role/aws"
  version = "~> 6.0"

  roles = {
    (local.role_name) = {
      trust = { services = ["ec2.amazonaws.com"] }

      inline_policies = {
        read-parameters = { json = module.ssm_parameter.read_policy_json }
      }
    }
  }
}
```

## Examples

- [`examples/minimal`](./examples/minimal) - one `SecureString` whose value is never in state.
- [`examples/complete`](./examples/complete) - the settings of one application, a secret under a key of
  your own, and the role that can read them.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resource this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a parameter comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `secure_string` | `aws_ssm_parameter` | Set `type` to `SecureString`, so that the value is encrypted at rest. |
| `has_description` | `aws_ssm_parameter` | Set `description`, so that whoever finds the parameter knows what it is for. |
| `standard_tier` | `aws_ssm_parameter` | Set `tier` to `Standard`, so that there is no charge for the parameter. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-aws` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just schema-coverage` (every provider argument and block exposed; needs uv), `just plan`,
`just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform policies and
their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy
recipes mirror the action; `just e2e` applies an example then always destroys it, defaulting to
`minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Both the file and this table are reviewed
in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | >= 6.59.0, < 7.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | >= 6.59.0, < 7.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_ssm_parameter.this](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/ssm_parameter) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_partition.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/partition) | data source |
| [aws_region.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/region) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_parameters"></a> [parameters](#input\_parameters) | Parameters to create, keyed by name. A path in the name (/ldo/dev/app/log\_level) is what groups<br/>parameters. A name takes letters, digits and \_ . - with a slash between levels: a name with a<br/>path begins with a slash and has at most 15 levels. It cannot begin with aws or ssm, with or<br/>without the slash and whatever the case. The parameter's whole ARN is at most 1011 characters.<br/>A new name makes a new parameter.<br/><br/>Secure defaults: type = "SecureString", so the value is encrypted at rest, and tier =<br/>"Standard", which has no charge.<br/><br/>VALUE: each parameter takes its value from one place:<br/>- values\_wo: write-only, never stored in state. Set value\_wo\_version here, starting at 1, and<br/>  raise it to write the value again: Terraform cannot see a write-only value change. Raise it<br/>  with any other change to the parameter too, apart from its tags, or the provider sends an<br/>  empty value and AWS refuses it.<br/>- value: kept in state, and hidden in plans. Terraform follows the value.<br/>- insecure\_value: kept in state, and shown in plans. For String and StringList only.<br/>A StringList is one string with commas between the items, and no item can hold a comma.<br/><br/>type is SecureString, String or StringList. tier is Standard (a value up to 4 KB), Advanced (up<br/>to 8 KB, and charged) or Intelligent-Tiering, which picks Advanced only when it has to. A move<br/>from Advanced back to Standard replaces the parameter.<br/><br/>key\_id is the KMS key that encrypts a SecureString, by ARN or key id: a symmetric key in the<br/>same Region. Unset, AWS uses its own key alias/aws/ssm. Another alias is refused, because an IAM<br/>policy cannot name a key by its alias and the read policy has to name it.<br/><br/>data\_type is text (the default, not checked), aws:ec2:image (AWS checks that a String is an AMI<br/>this account can use) or aws:ssm:integration (a SecureString for an Automation webhook).<br/>allowed\_pattern is a regular expression that the value has to match. overwrite = true takes over<br/>a parameter that exists already; by default Terraform refuses to.<br/><br/>Only the value is encrypted: put nothing secret in a name, a description or a tag. tags are<br/>added to the module's tags. | <pre>map(object({<br/>    description = optional(string)<br/>    type        = optional(string, "SecureString")<br/>    tier        = optional(string, "Standard")<br/>    data_type   = optional(string, "text")<br/><br/>    # Where the value comes from. A write-only value is given in values_wo, never here.<br/>    value            = optional(string)<br/>    insecure_value   = optional(string)<br/>    value_wo_version = optional(number)<br/><br/>    key_id          = optional(string)<br/>    allowed_pattern = optional(string)<br/>    overwrite       = optional(bool, false)<br/><br/>    tags = optional(map(string), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_region"></a> [region](#input\_region) | Region to create the parameters in. Unset means the provider's region. | `string` | `null` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the parameters. | `map(string)` | `{}` | no |
| <a name="input_values_wo"></a> [values\_wo](#input\_values\_wo) | The values that stay out of state, keyed by the same name used in parameters. This is the way to<br/>give a secret. The variable is ephemeral: its values are used only during the run, written<br/>through the provider's write-only value\_wo, and never stored in the plan or the state. Give it<br/>from an ephemeral source (an ephemeral variable or resource), and set value\_wo\_version on the<br/>parameter. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_arns"></a> [arns](#output\_arns) | Map of parameter name to ARN. This is what other modules and IAM policies take as the parameter. |
| <a name="output_names"></a> [names](#output\_names) | Map of parameter name to the name again. A value from here is known only once the parameter exists, so it orders what uses it after the parameter. |
| <a name="output_parameters"></a> [parameters](#output\_parameters) | Map of parameter name to the whole parameter, as the provider gives it. Sensitive, because it holds the values that are kept in state. A write-only value is not in it. |
| <a name="output_read_policy_json"></a> [read\_policy\_json](#output\_read\_policy\_json) | IAM policy, as JSON, that lets its holder read every parameter of this module and nothing else, and decrypt with their customer keys through Parameter Store. Null without parameters. |
| <a name="output_read_policy_json_by_parameter"></a> [read\_policy\_json\_by\_parameter](#output\_read\_policy\_json\_by\_parameter) | Map of parameter name to an IAM policy, as JSON, that lets its holder read that parameter only. |
| <a name="output_types"></a> [types](#output\_types) | Map of parameter name to its type: SecureString, String or StringList. |
| <a name="output_versions"></a> [versions](#output\_versions) | Map of parameter name to the number of its version. AWS adds one at every change. |
<!-- END_TF_DOCS -->
