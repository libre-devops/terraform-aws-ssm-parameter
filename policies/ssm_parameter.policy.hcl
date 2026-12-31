# The defaults of this module's Parameter Store parameters, and a description to go with them. In an HCP Terraform or
# Terraform Enterprise policy set they check every aws_ssm_parameter in a plan, whichever module or resource block it
# comes from.
policy {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59.0, < 7.0.0"
    }
  }
}

resource_policy "aws_ssm_parameter" "secure_string" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.type == "SecureString"
    error_message = "Set type to SecureString, so that the value is encrypted at rest. Ignore this for a plain setting that anyone may see."
  }
}

resource_policy "aws_ssm_parameter" "has_description" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.description != null && attrs.description != ""
    error_message = "Set description, so that whoever finds the parameter knows what it is for. It is not encrypted, so put nothing secret in it."
  }
}

resource_policy "aws_ssm_parameter" "standard_tier" {
  enforcement_level = "advisory"

  enforce {
    # AWS uses Standard when the argument is left out, unless the account's default tier was changed.
    condition     = attrs.tier == null || attrs.tier == "Standard"
    error_message = "Set tier to Standard, so that there is no charge for the parameter. Ignore this for a value over 4 KB, or a parameter that another account reads."
  }
}
