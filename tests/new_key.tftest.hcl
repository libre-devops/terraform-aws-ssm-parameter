# A customer key that is made in the same apply as the parameter it encrypts. The aws provider is
# mocked, so the apply makes nothing and calls nothing.

mock_provider "aws" {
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
}

# An apply, because the key's ARN is not known at plan. It fails at its own plan if the module, or
# the caller that asks whether it was given a policy, needs the ARN before that.
run "key_made_in_the_same_apply" {
  command = apply

  module {
    source = "./tests/new_key_caller"
  }

  assert {
    condition     = jsondecode(output.attached["read"]).Statement[1].Resource == ["arn:aws:kms:eu-west-2:111122223333:key/1234abcd-12ab-34cd-56ef-1234567890ab"]
    error_message = "The read policy should name the key once its ARN is known."
  }
}
