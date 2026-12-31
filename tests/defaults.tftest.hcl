# Plan-time tests for the module. The aws provider is mocked, so no credentials and no cloud calls
# are needed:
#   terraform init -backend=false && terraform test

# The values below are known at plan, so that a test can follow them to the outputs. The provider
# fills in value and insecure_value when they are left out: here they come back empty.
mock_provider "aws" {
  override_during = plan

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  mock_data "aws_region" {
    defaults = {
      region = "eu-west-2"
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "111122223333"
    }
  }

  mock_resource "aws_ssm_parameter" {
    defaults = {
      arn            = "arn:aws:ssm:eu-west-2:111122223333:parameter/mocked"
      id             = "mocked"
      insecure_value = ""
      value          = ""
      version        = 7
    }
  }
}

variables {
  parameters = {
    "/ldo/tst/app/password" = { value_wo_version = 1 }
  }
  values_wo = {
    "/ldo/tst/app/password" = "write-only-value"
  }
}

# What the module builds from the required inputs: a name and a write-only value.
run "secure_defaults" {
  command = plan

  assert {
    condition     = length(aws_ssm_parameter.this) == 1 && aws_ssm_parameter.this["/ldo/tst/app/password"].name == "/ldo/tst/app/password"
    error_message = "The parameter's name should be the map key."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/password"].type == "SecureString" && aws_ssm_parameter.this["/ldo/tst/app/password"].key_id == "alias/aws/ssm"
    error_message = "A parameter should be a SecureString under the AWS managed key by default."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/password"].tier == "Standard" && aws_ssm_parameter.this["/ldo/tst/app/password"].data_type == "text"
    error_message = "A parameter should be in the free tier, with the data type text, by default."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/password"].value_wo_version == 1 && nonsensitive(aws_ssm_parameter.this["/ldo/tst/app/password"].value) == "" && aws_ssm_parameter.this["/ldo/tst/app/password"].insecure_value == ""
    error_message = "A value in values_wo should go through value_wo only, so nothing is kept in state."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/password"].overwrite == null
    error_message = "overwrite should be left unset by default: false would refuse the provider's own updates."
  }
}

run "settings_pass_through" {
  command = plan

  variables {
    region = "eu-west-1"
    parameters = {
      "/ldo/tst/app/token" = {
        description      = "Token for the orders API."
        key_id           = "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
        allowed_pattern  = "^[a-z-]+$"
        overwrite        = true
        value_wo_version = 3
      }
    }
    values_wo = { "/ldo/tst/app/token" = "write-only-value" }
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/token"].description == "Token for the orders API." && aws_ssm_parameter.this["/ldo/tst/app/token"].allowed_pattern == "^[a-z-]+$"
    error_message = "description and allowed_pattern should pass through."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/token"].key_id == "arn:aws:kms:eu-west-1:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"
    error_message = "key_id should pass through."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/token"].overwrite == true
    error_message = "overwrite = true should pass through."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/token"].value_wo_version == 3
    error_message = "value_wo_version should pass through, so that raising it writes the value again."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/token"].region == "eu-west-1" && data.aws_region.current.region == "eu-west-1"
    error_message = "region should reach the parameter and the read policy."
  }
}

run "tags_are_merged" {
  command = plan

  variables {
    tags = { Environment = "tst", Owner = "platform" }
    parameters = {
      "/ldo/tst/app/password" = {
        value_wo_version = 1
        tags             = { Component = "database", Owner = "data" }
      }
    }
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/password"].tags == tomap({ Environment = "tst", Owner = "data", Component = "database" })
    error_message = "A parameter's own tags should be merged over the module's tags."
  }
}

run "plain_settings" {
  command = plan

  variables {
    parameters = {
      "/ldo/tst/app/log_level" = { type = "String", insecure_value = "info" }
      "/ldo/tst/app/regions"   = { type = "StringList", insecure_value = "eu-west-1,eu-west-2" }
      "/ldo/tst/app/image"     = { type = "String", data_type = "aws:ec2:image", insecure_value = "ami-0123456789abcdef0" }
    }
    values_wo = {}
  }

  expect_failures = [check.parameters_are_encrypted]

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/log_level"].type == "String" && aws_ssm_parameter.this["/ldo/tst/app/log_level"].insecure_value == "info"
    error_message = "A String should take insecure_value."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/regions"].type == "StringList" && aws_ssm_parameter.this["/ldo/tst/app/regions"].insecure_value == "eu-west-1,eu-west-2"
    error_message = "A StringList should take insecure_value."
  }

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/image"].data_type == "aws:ec2:image"
    error_message = "data_type should pass through."
  }

  assert {
    condition     = length(jsondecode(output.read_policy_json).Statement) == 1
    error_message = "Parameters that are not encrypted need no permission on a key."
  }
}

run "webhook_integration" {
  command = plan

  variables {
    parameters = {
      "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/chat" = { data_type = "aws:ssm:integration", value_wo_version = 1 }
    }
    values_wo = { "/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/chat" = "{}" }
  }

  assert {
    condition     = aws_ssm_parameter.this["/d9d01087-4a3f-49e0-b0b4-d568d7826553/ssm/integrations/webhook/chat"].data_type == "aws:ssm:integration"
    error_message = "A SecureString should take the data type of an Automation webhook."
  }
}

# The value is marked sensitive, as one from another resource is.
run "warns_on_a_value_kept_in_state" {
  command = plan

  variables {
    parameters = {
      "/ldo/tst/app/password" = { value = sensitive("in-state-value") }
    }
    values_wo = {}
  }

  expect_failures = [check.values_stay_out_of_state]

  assert {
    condition     = nonsensitive(aws_ssm_parameter.this["/ldo/tst/app/password"].value) == "in-state-value" && aws_ssm_parameter.this["/ldo/tst/app/password"].value_wo_version == null
    error_message = "value should be written through value, with no value_wo_version."
  }
}

# Only a SecureString is held to it: a String is not a secret, and value only hides it in plans.
run "a_plain_value_in_state_is_fine" {
  command = plan

  variables {
    parameters = {
      "/ldo/tst/app/log_level" = { type = "String", value = "info" }
    }
    values_wo = {}
  }

  expect_failures = [check.parameters_are_encrypted]

  assert {
    condition     = nonsensitive(aws_ssm_parameter.this["/ldo/tst/app/log_level"].value) == "info"
    error_message = "A String should take value too."
  }
}

run "warns_on_a_tier_that_is_charged" {
  command = plan

  variables {
    parameters = {
      "/ldo/tst/app/large" = { tier = "Advanced", value_wo_version = 1 }
      "/ldo/tst/app/grows" = { tier = "Intelligent-Tiering", value_wo_version = 1 }
    }
    # 8000 characters, which only these two tiers take.
    values_wo = {
      "/ldo/tst/app/large" = join("", [for i in range(800) : "aaaaaaaaaa"])
      "/ldo/tst/app/grows" = join("", [for i in range(800) : "aaaaaaaaaa"])
    }
  }

  expect_failures = [check.tier_is_free]

  assert {
    condition     = aws_ssm_parameter.this["/ldo/tst/app/large"].tier == "Advanced" && aws_ssm_parameter.this["/ldo/tst/app/grows"].tier == "Intelligent-Tiering"
    error_message = "tier should pass through."
  }
}

run "warns_without_parameters" {
  command = plan

  variables {
    parameters = {}
    values_wo  = {}
  }

  expect_failures = [check.has_parameters]

  assert {
    condition     = output.read_policy_json == null && length(output.read_policy_json_by_parameter) == 0
    error_message = "With no parameters there is no policy to write."
  }
}

run "read_policy_without_a_customer_key" {
  command = plan

  variables {
    parameters = {
      "/ldo/tst/app/password" = { value_wo_version = 1 }
      "/ldo/tst/app/token"    = { value_wo_version = 1, key_id = "alias/aws/ssm" }
      "license"               = { value_wo_version = 1, key_id = "arn:aws:kms:eu-west-2:111122223333:alias/aws/ssm" }
    }
    values_wo = {
      "/ldo/tst/app/password" = "one"
      "/ldo/tst/app/token"    = "two"
      "license"               = "three"
    }
  }

  assert {
    condition = output.read_policy_json == jsonencode({
      Version = "2012-10-17"
      Statement = [{
        Sid    = "ReadParameters"
        Effect = "Allow"
        Action = ["ssm:GetParameter", "ssm:GetParameterHistory", "ssm:GetParameters"]
        Resource = [
          "arn:aws:ssm:eu-west-2:111122223333:parameter/ldo/tst/app/password",
          "arn:aws:ssm:eu-west-2:111122223333:parameter/ldo/tst/app/token",
          "arn:aws:ssm:eu-west-2:111122223333:parameter/license",
        ]
      }]
    })
    error_message = "The policy should name each parameter, with one slash after parameter, and leave out the AWS managed key."
  }
}

run "read_policy_with_customer_keys" {
  command = plan

  variables {
    region = "eu-west-1"
    parameters = {
      "/ldo/tst/app/a" = { value_wo_version = 1, key_id = "arn:aws:kms:eu-west-1:444455556666:key/1234abcd-12ab-34cd-56ef-1234567890ab" }
      "/ldo/tst/app/b" = { value_wo_version = 1, key_id = "arn:aws:kms:eu-west-1:444455556666:key/1234abcd-12ab-34cd-56ef-1234567890ab" }
      "/ldo/tst/app/c" = { value_wo_version = 1, key_id = "mrk-1234abcd12ab34cd56ef1234567890ab" }
      "/ldo/tst/app/d" = { value_wo_version = 1 }
    }
    values_wo = {
      "/ldo/tst/app/a" = "one"
      "/ldo/tst/app/b" = "two"
      "/ldo/tst/app/c" = "three"
      "/ldo/tst/app/d" = "four"
    }
  }

  assert {
    condition = jsondecode(output.read_policy_json).Statement[1] == {
      Sid    = "DecryptParameters"
      Effect = "Allow"
      Action = ["kms:Decrypt"]
      Resource = [
        "arn:aws:kms:eu-west-1:444455556666:key/1234abcd-12ab-34cd-56ef-1234567890ab",
        "arn:aws:kms:eu-west-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab",
      ]
      Condition = { StringEquals = { "kms:ViaService" = "ssm.eu-west-1.amazonaws.com" } }
    }
    error_message = "The policy should let the reader decrypt with each customer key once, by its ARN, and through Parameter Store only."
  }

  assert {
    condition     = length(jsondecode(output.read_policy_json).Statement) == 2 && length(jsondecode(output.read_policy_json).Statement[0].Resource) == 4
    error_message = "One policy should cover every parameter."
  }

  assert {
    condition     = jsondecode(output.read_policy_json_by_parameter["/ldo/tst/app/c"]).Statement[0].Resource == ["arn:aws:ssm:eu-west-1:111122223333:parameter/ldo/tst/app/c"]
    error_message = "The policy of one parameter should name that parameter only."
  }

  assert {
    condition     = jsondecode(output.read_policy_json_by_parameter["/ldo/tst/app/c"]).Statement[1].Resource == ["arn:aws:kms:eu-west-1:111122223333:key/mrk-1234abcd12ab34cd56ef1234567890ab"]
    error_message = "The policy of one parameter should name the key of that parameter only."
  }

  assert {
    condition     = length(jsondecode(output.read_policy_json_by_parameter["/ldo/tst/app/d"]).Statement) == 1
    error_message = "The policy of a parameter with no customer key should have no statement on keys."
  }
}

# AWS checks this action against the path that is asked for and gives everything below it, and
# DescribeParameters cannot be held to a parameter.
run "read_policy_gives_nothing_else" {
  command = plan

  assert {
    condition     = !strcontains(output.read_policy_json, "GetParametersByPath") && !strcontains(output.read_policy_json, "DescribeParameters") && !strcontains(output.read_policy_json, "*")
    error_message = "The policy should give no action that reaches past the parameters, and no wildcard."
  }
}

run "outputs" {
  command = plan

  assert {
    condition     = output.arns["/ldo/tst/app/password"] == "arn:aws:ssm:eu-west-2:111122223333:parameter/mocked" && output.names["/ldo/tst/app/password"] == "mocked"
    error_message = "arns and names should come from the parameter, so that they order what uses them after it."
  }

  assert {
    condition     = output.types["/ldo/tst/app/password"] == "SecureString" && output.versions["/ldo/tst/app/password"] == 7
    error_message = "types and versions should describe the parameter."
  }

  assert {
    condition     = nonsensitive(output.parameters["/ldo/tst/app/password"].name) == "/ldo/tst/app/password" && keys(output.read_policy_json_by_parameter) == ["/ldo/tst/app/password"]
    error_message = "parameters should hold the whole parameter, and each parameter should have a policy."
  }
}

run "takes_a_name_with_15_levels" {
  command = plan

  variables {
    parameters = { "/L1/L2/L3/L4/L5/L6/L7/L8/L9/L10/L11/L12/L13/L14/name" = { value_wo_version = 1 } }
    values_wo  = { "/L1/L2/L3/L4/L5/L6/L7/L8/L9/L10/L11/L12/L13/L14/name" = "one" }
  }

  assert {
    condition     = length(aws_ssm_parameter.this) == 1
    error_message = "15 levels, the last part included, should be taken."
  }
}

run "refuses_a_name_with_16_levels" {
  command = plan

  variables {
    parameters = { "/L1/L2/L3/L4/L5/L6/L7/L8/L9/L10/L11/L12/L13/L14/L15/name" = { value_wo_version = 1 } }
    values_wo  = { "/L1/L2/L3/L4/L5/L6/L7/L8/L9/L10/L11/L12/L13/L14/L15/name" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_characters_aws_does_not_take" {
  command = plan

  variables {
    parameters = { "/ldo/tst/has space" = { value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/has space" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_path_without_a_slash_at_the_start" {
  command = plan

  variables {
    parameters = { "ldo/tst/password" = { value_wo_version = 1 } }
    values_wo  = { "ldo/tst/password" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_name_that_begins_with_aws" {
  command = plan

  variables {
    parameters = { "/AWS/tst/password" = { value_wo_version = 1 } }
    values_wo  = { "/AWS/tst/password" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_name_that_begins_with_ssm" {
  command = plan

  variables {
    parameters = { "ssm-password" = { value_wo_version = 1 } }
    values_wo  = { "ssm-password" = "one" }
  }

  expect_failures = [var.parameters]
}

# 966 characters and the 45 of arn:aws:ssm:eu-west-2:111122223333:parameter/ are the 1011 AWS takes.
run "takes_the_longest_name" {
  command = plan

  variables {
    parameters = { (join("", [for i in range(966) : "a"])) = { value_wo_version = 1 } }
    values_wo  = { (join("", [for i in range(966) : "a"])) = "one" }
  }

  assert {
    condition     = length(aws_ssm_parameter.this) == 1
    error_message = "A name whose ARN has 1011 characters should be taken."
  }
}

run "refuses_a_name_that_is_too_long" {
  command = plan

  variables {
    parameters = { (join("", [for i in range(967) : "a"])) = { value_wo_version = 1 } }
    values_wo  = { (join("", [for i in range(967) : "a"])) = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_two_names_that_differ_in_the_first_slash" {
  command = plan

  variables {
    parameters = {
      "password"  = { value_wo_version = 1 }
      "/password" = { value_wo_version = 1 }
    }
    values_wo = {
      "password"  = "one"
      "/password" = "two"
    }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_type_aws_does_not_have" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { type = "Secret", value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_tier_aws_does_not_have" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { tier = "Free", value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_data_type_the_provider_does_not_take" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { data_type = "integer", value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "1" }
  }

  expect_failures = [var.parameters]
}

run "refuses_an_image_that_is_a_secure_string" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { data_type = "aws:ec2:image", value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "ami-0123456789abcdef0" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_webhook_that_is_a_string" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { type = "String", data_type = "aws:ssm:integration", insecure_value = "{}" } }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_a_parameter_with_no_value" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = {} }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_a_value_from_two_places" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value = "one", value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "two" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_value_for_a_parameter_that_is_not_there" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "one", "/ldo/tst/typo" = "two" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_write_only_value_without_a_version" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = {} }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_version_without_a_write_only_value" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value = "one", value_wo_version = 1 } }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_a_version_that_is_not_a_whole_number" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1.5 } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_secure_string_that_plans_would_show" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { insecure_value = "one" } }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_an_empty_value" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = "" }
  }

  expect_failures = [var.parameters]
}

run "takes_the_longest_value_of_the_standard_tier" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = join("", [for i in range(1024) : "aaaa"]) }
  }

  assert {
    condition     = length(aws_ssm_parameter.this) == 1
    error_message = "The Standard tier should take 4096 characters."
  }
}

run "refuses_a_value_too_long_for_the_standard_tier" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1 } }
    values_wo  = { "/ldo/tst/a" = join("", concat(["a"], [for i in range(1024) : "aaaa"])) }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_value_too_long_for_any_tier" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { type = "String", tier = "Advanced", insecure_value = join("", concat(["a"], [for i in range(1024) : "aaaaaaaa"])) } }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_a_key_on_a_string" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { type = "String", insecure_value = "one", key_id = "1234abcd-12ab-34cd-56ef-1234567890ab" } }
    values_wo  = {}
  }

  expect_failures = [var.parameters]
}

run "refuses_a_key_by_its_alias" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1, key_id = "alias/kms-ldo-euw2-tst-001" } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_a_description_that_is_too_long" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1, description = join("", concat(["a"], [for i in range(256) : "aaaa"])) } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}

run "refuses_an_allowed_pattern_that_is_too_long" {
  command = plan

  variables {
    parameters = { "/ldo/tst/a" = { value_wo_version = 1, allowed_pattern = join("", concat(["a"], [for i in range(256) : "aaaa"])) } }
    values_wo  = { "/ldo/tst/a" = "one" }
  }

  expect_failures = [var.parameters]
}
