variable "parameters" {
  description = <<-EOT
    Parameters to create, keyed by name. A path in the name (/ldo/dev/app/log_level) is what groups
    parameters. A name takes letters, digits and _ . - with a slash between levels: a name with a
    path begins with a slash and has at most 15 levels. It cannot begin with aws or ssm, with or
    without the slash and whatever the case. The parameter's whole ARN is at most 1011 characters.
    A new name makes a new parameter.

    Secure defaults: type = "SecureString", so the value is encrypted at rest, and tier =
    "Standard", which has no charge.

    VALUE: each parameter takes its value from one place:
    - values_wo: write-only, never stored in state. Set value_wo_version here, starting at 1, and
      raise it to write the value again: Terraform cannot see a write-only value change. Raise it
      with any other change to the parameter too, apart from its tags, or the provider sends an
      empty value and AWS refuses it.
    - value: kept in state, and hidden in plans. Terraform follows the value.
    - insecure_value: kept in state, and shown in plans. For String and StringList only.
    A StringList is one string with commas between the items, and no item can hold a comma.

    type is SecureString, String or StringList. tier is Standard (a value up to 4 KB), Advanced (up
    to 8 KB, and charged) or Intelligent-Tiering, which picks Advanced only when it has to. A move
    from Advanced back to Standard replaces the parameter.

    key_id is the KMS key that encrypts a SecureString, by ARN or key id: a symmetric key in the
    same Region. Unset, AWS uses its own key alias/aws/ssm. Another alias is refused, because an IAM
    policy cannot name a key by its alias and the read policy has to name it.

    data_type is text (the default, not checked), aws:ec2:image (AWS checks that a String is an AMI
    this account can use) or aws:ssm:integration (a SecureString for an Automation webhook).
    allowed_pattern is a regular expression that the value has to match. overwrite = true takes over
    a parameter that exists already; by default Terraform refuses to.

    Only the value is encrypted: put nothing secret in a name, a description or a tag. tags are
    added to the module's tags.
  EOT
  type = map(object({
    description = optional(string)
    type        = optional(string, "SecureString")
    tier        = optional(string, "Standard")
    data_type   = optional(string, "text")

    # Where the value comes from. A write-only value is given in values_wo, never here.
    value            = optional(string)
    insecure_value   = optional(string)
    value_wo_version = optional(number)

    key_id          = optional(string)
    allowed_pattern = optional(string)
    overwrite       = optional(bool, false)

    tags = optional(map(string), {})
  }))
  default  = {}
  nullable = false

  validation {
    condition     = alltrue([for name in keys(var.parameters) : can(regex("^([a-zA-Z0-9_.-]+|(/[a-zA-Z0-9_.-]+)+)$", name))])
    error_message = "Each parameter name must be letters, digits and the characters _ . and -, with a slash between levels. A name with a path begins with a slash and does not end with one: /ldo/dev/app/log_level."
  }

  validation {
    condition     = alltrue([for name in keys(var.parameters) : !can(regex("^/?(aws|ssm)", lower(name)))])
    error_message = "A parameter name must not begin with aws or ssm, in upper or lower case and with or without a slash before it: AWS keeps those names for itself."
  }

  validation {
    condition     = alltrue([for name in keys(var.parameters) : length(split("/", trimprefix(name, "/"))) <= 15])
    error_message = "A parameter name must have at most 15 levels, the last part of the name included."
  }

  validation {
    condition     = alltrue([for name in keys(var.parameters) : length("${local.arn_prefix}${trimprefix(name, "/")}") <= 1011])
    error_message = "A parameter name is too long: AWS takes 1011 characters, and counts the part of the ARN that comes before the name (arn:aws:ssm:eu-west-2:111122223333:parameter/ is 45)."
  }

  validation {
    condition     = length(distinct([for name in keys(var.parameters) : trimprefix(name, "/")])) == length(var.parameters)
    error_message = "Two parameter names differ only in the slash at the start. AWS takes log_level and /log_level as the same name."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : contains(["SecureString", "String", "StringList"], p.type)])
    error_message = "type must be SecureString, String or StringList."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : contains(["Standard", "Advanced", "Intelligent-Tiering"], p.tier)])
    error_message = "tier must be Standard, Advanced or Intelligent-Tiering."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : contains(["text", "aws:ec2:image", "aws:ssm:integration"], p.data_type)])
    error_message = "data_type must be text, aws:ec2:image or aws:ssm:integration. AWS has more of them, which the Terraform provider does not take."
  }

  validation {
    condition = alltrue([
      for p in values(var.parameters) : (p.data_type != "aws:ec2:image" || p.type == "String") && (p.data_type != "aws:ssm:integration" || p.type == "SecureString")
    ])
    error_message = "data_type aws:ec2:image is for a String, and aws:ssm:integration for a SecureString."
  }

  # The checks across parameters and values_wo live here only: Terraform orders validations after
  # the variables they read, so checks on both sides would form a cycle.
  validation {
    condition     = alltrue([for name in keys(var.values_wo) : contains(keys(var.parameters), name)])
    error_message = "Every name in values_wo must be a parameter in parameters."
  }

  validation {
    condition = alltrue([
      for name, p in var.parameters : length([
        for given in [p.value != null, p.insecure_value != null, contains(keys(var.values_wo), name)] : given if given
      ]) == 1
    ])
    error_message = "Each parameter takes its value from exactly one place: values_wo, value or insecure_value."
  }

  validation {
    condition     = alltrue([for name, p in var.parameters : (p.value_wo_version != null) == contains(keys(var.values_wo), name)])
    error_message = "value_wo_version goes with a value in values_wo: set it on each parameter that has one there (start at 1), and leave it unset on the others."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : p.value_wo_version == null ? true : p.value_wo_version >= 1 && floor(p.value_wo_version) == p.value_wo_version])
    error_message = "value_wo_version must be a whole number of at least 1: start at 1 and raise it to write the value again."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : !(p.type == "SecureString" && p.insecure_value != null)])
    error_message = "insecure_value is shown in plans, so it is for String and StringList only. Give a SecureString in values_wo or value."
  }

  validation {
    condition = alltrue(flatten([
      for name, p in var.parameters : [for value in [p.value, p.insecure_value, lookup(var.values_wo, name, null)] : value != ""]
    ]))
    error_message = "A value must not be empty: AWS takes at least one character."
  }

  # Counted in characters, and the limits are in KB: a value with accents can still be refused.
  validation {
    condition = alltrue(flatten([
      for name, p in var.parameters : [
        for value in [p.value, p.insecure_value, lookup(var.values_wo, name, null)] : value == null ? true : length(value) <= (p.tier == "Standard" ? 4096 : 8192)
      ]
    ]))
    error_message = "A value is too long for its tier: Standard takes 4 KB (4096), and Advanced and Intelligent-Tiering 8 KB (8192)."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : p.key_id == null || p.type == "SecureString"])
    error_message = "key_id is for a SecureString only: a String and a StringList are not encrypted with a key."
  }

  validation {
    condition = alltrue([
      for p in values(var.parameters) : p.key_id == null ? true : can(regex("^((arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:)?alias/aws/ssm|(arn:aws[a-z-]*:kms:[a-z0-9-]+:[0-9]{12}:key/)?[a-zA-Z0-9-]+)$", p.key_id))
    ])
    error_message = "key_id must be the ARN or the id of a KMS key (the arns output of libre-devops/kms-key/aws). An alias is refused, apart from alias/aws/ssm: an IAM policy cannot name a key by its alias, so nobody could decrypt with the read policy."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : p.description == null ? true : length(p.description) <= 1024])
    error_message = "description must be 1024 characters or fewer."
  }

  validation {
    condition     = alltrue([for p in values(var.parameters) : p.allowed_pattern == null ? true : length(p.allowed_pattern) <= 1024])
    error_message = "allowed_pattern must be 1024 characters or fewer."
  }
}

variable "region" {
  description = "Region to create the parameters in. Unset means the provider's region."
  type        = string
  default     = null
}

variable "tags" {
  description = "Tags to apply to the parameters."
  type        = map(string)
  default     = {}
  nullable    = false
}

variable "values_wo" {
  description = <<-EOT
    The values that stay out of state, keyed by the same name used in parameters. This is the way to
    give a secret. The variable is ephemeral: its values are used only during the run, written
    through the provider's write-only value_wo, and never stored in the plan or the state. Give it
    from an ephemeral source (an ephemeral variable or resource), and set value_wo_version on the
    parameter.
  EOT
  type        = map(string)
  default     = {}
  ephemeral   = true
  nullable    = false
}
