policytest {
  targets = ["ssm_parameter.policy.hcl"]
}

# What the module builds when only the required inputs and a description are given.
resource "aws_ssm_parameter" "module_defaults_with_a_description" {
  attrs = {
    type        = "SecureString"
    description = "Password of the orders database."
    tier        = "Standard"
  }
}

# A hand-written parameter that leaves the tier to AWS, which uses Standard.
resource "aws_ssm_parameter" "tier_left_out" {
  attrs = {
    type        = "SecureString"
    description = "Password of the orders database."
    tier        = null
  }
}

resource "aws_ssm_parameter" "plain_string" {
  expect_failure = true
  attrs = {
    type        = "String"
    description = "Log level of the orders API."
    tier        = "Standard"
  }
}

resource "aws_ssm_parameter" "plain_list" {
  expect_failure = true
  attrs = {
    type        = "StringList"
    description = "Regions the orders API runs in."
    tier        = "Standard"
  }
}

resource "aws_ssm_parameter" "description_left_out" {
  expect_failure = true
  attrs = {
    type        = "SecureString"
    description = null
    tier        = "Standard"
  }
}

resource "aws_ssm_parameter" "description_empty" {
  expect_failure = true
  attrs = {
    type        = "SecureString"
    description = ""
    tier        = "Standard"
  }
}

resource "aws_ssm_parameter" "advanced_tier" {
  expect_failure = true
  attrs = {
    type        = "SecureString"
    description = "Certificate chain of the orders API."
    tier        = "Advanced"
  }
}

resource "aws_ssm_parameter" "intelligent_tiering" {
  expect_failure = true
  attrs = {
    type        = "SecureString"
    description = "Certificate chain of the orders API."
    tier        = "Intelligent-Tiering"
  }
}
