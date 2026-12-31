# Parameter Store parameters keyed by name, with secure defaults: each one is a SecureString in the
# free Standard tier unless it says otherwise. The module also writes the IAM policy that lets a
# reader read these parameters and nothing else.

# The partition and the Region are in the provider already. The account id is asked of AWS.
data "aws_partition" "current" {}

data "aws_region" "current" {
  region = var.region
}

data "aws_caller_identity" "current" {}

locals {
  partition  = data.aws_partition.current.partition
  region     = data.aws_region.current.region
  account_id = data.aws_caller_identity.current.account_id

  # Written here and not read from the parameters, so that a plan shows what a reader can read. The
  # ARN has one slash after parameter, whether or not the name begins with one.
  arn_prefix = "arn:${local.partition}:ssm:${local.region}:${local.account_id}:parameter/"
  arns       = { for name in keys(var.parameters) : name => "${local.arn_prefix}${trimprefix(name, "/")}" }

  # The customer key of each parameter, in a list that is empty without one. An IAM policy names a
  # key by its ARN only. The AWS managed key lets every identity in the account decrypt.
  key_arns = {
    for name, p in var.parameters : name => [
      for key in p.key_id == null ? [] : [p.key_id] :
      startswith(key, "arn:") ? key : "arn:${local.partition}:kms:${local.region}:${local.account_id}:key/${key}"
      if !endswith(key, "alias/aws/ssm")
    ]
  }

  # The parameters in each policy: one policy for each parameter, and * for all of them, which no
  # parameter can be called.
  policy_parameters = merge(
    { "*" = keys(var.parameters) },
    { for name in keys(var.parameters) : name => [name] }
  )

  # ssm:GetParametersByPath is left out: AWS checks it against the path that is asked for, and gives
  # everything below that path, whoever made it. jsonencode is never null, even when a key is not
  # known until apply, so another module can tell at plan that it was given a policy.
  read_policies = {
    for policy, names in local.policy_parameters : policy => jsonencode({
      Version = "2012-10-17"
      Statement = concat(
        [{
          Sid      = "ReadParameters"
          Effect   = "Allow"
          Action   = ["ssm:GetParameter", "ssm:GetParameterHistory", "ssm:GetParameters"]
          Resource = [for name in names : local.arns[name]]
        }],
        [
          for keys in [distinct(flatten([for name in names : local.key_arns[name]]))] : {
            Sid       = "DecryptParameters"
            Effect    = "Allow"
            Action    = ["kms:Decrypt"]
            Resource  = keys
            Condition = { StringEquals = { "kms:ViaService" = "ssm.${local.region}.amazonaws.com" } }
          } if length(keys) > 0
        ]
      )
    })
  }
}

# arn is left out: AWS gives a parameter its ARN, and the provider sends nothing for it.
resource "aws_ssm_parameter" "this" {
  for_each = var.parameters

  region = var.region
  tags   = merge(var.tags, each.value.tags)

  name            = each.key
  description     = each.value.description
  type            = each.value.type
  tier            = each.value.tier
  data_type       = each.value.data_type
  allowed_pattern = each.value.allowed_pattern

  # The AWS managed key is named, because the provider keeps the old key when key_id is taken away.
  key_id = each.value.type == "SecureString" ? coalesce(each.value.key_id, "alias/aws/ssm") : null

  value            = each.value.value
  insecure_value   = each.value.insecure_value
  value_wo         = lookup(var.values_wo, each.key, null)
  value_wo_version = each.value.value_wo_version

  # Unset, the provider refuses a parameter that exists at create and updates its own afterwards.
  # false would refuse the updates too.
  overwrite = each.value.overwrite ? true : null
}
