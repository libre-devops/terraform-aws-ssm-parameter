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
