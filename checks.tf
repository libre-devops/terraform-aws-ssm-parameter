# check blocks run after every plan and apply and emit a warning (without blocking) when an
# invariant is violated. They are the place to enforce module-wide consistency.

# The module does nothing without at least one parameter.
check "has_parameters" {
  assert {
    condition     = length(var.parameters) > 0
    error_message = "No parameters were supplied, so this module creates nothing."
  }
}

# Encryption at rest is the baseline, and a plain setting does not need it.
check "parameters_are_encrypted" {
  assert {
    condition     = alltrue([for p in values(var.parameters) : p.type == "SecureString"])
    error_message = "These parameters are String or StringList, so their values are not encrypted: ${join(", ", [for name, p in var.parameters : name if p.type != "SecureString"])}. Fine for plain settings."
  }
}

# A value in state can be read by anyone who can read the state, so write-only is the baseline.
check "values_stay_out_of_state" {
  assert {
    condition     = alltrue([for p in values(var.parameters) : !(p.type == "SecureString" && nonsensitive(p.value != null))])
    error_message = "These SecureString parameters are given by value, so their values are stored in Terraform state: ${join(", ", [for name, p in var.parameters : name if p.type == "SecureString" && nonsensitive(p.value != null)])}. Give them in values_wo instead. Fine for a value that is in state already."
  }
}

# Standard is the tier with no charge.
check "tier_is_free" {
  assert {
    condition     = alltrue([for p in values(var.parameters) : p.tier == "Standard"])
    error_message = "These parameters are in the Advanced or Intelligent-Tiering tier, which can be charged for: ${join(", ", [for name, p in var.parameters : name if p.tier != "Standard"])}. Fine for a value over 4 KB, or a parameter that another account reads."
  }
}
