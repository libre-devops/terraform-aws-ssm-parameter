output "arns" {
  description = "Map of parameter name to ARN. This is what other modules and IAM policies take as the parameter."
  value       = { for name, p in aws_ssm_parameter.this : name => p.arn }
}

output "names" {
  description = "Map of parameter name to the name again. A value from here is known only once the parameter exists, so it orders what uses it after the parameter."
  value       = { for name, p in aws_ssm_parameter.this : name => p.id }
}

output "parameters" {
  description = "Map of parameter name to the whole parameter, as the provider gives it. Sensitive, because it holds the values that are kept in state. A write-only value is not in it."
  value       = aws_ssm_parameter.this
  sensitive   = true
}

output "read_policy_json" {
  description = "IAM policy, as JSON, that lets its holder read every parameter of this module and nothing else, and decrypt with their customer keys through Parameter Store. Null without parameters."
  value       = length(var.parameters) == 0 ? null : local.read_policies["*"]
}

output "read_policy_json_by_parameter" {
  description = "Map of parameter name to an IAM policy, as JSON, that lets its holder read that parameter only."
  value       = { for name in keys(var.parameters) : name => local.read_policies[name] }
}

output "types" {
  description = "Map of parameter name to its type: SecureString, String or StringList."
  value       = { for name, p in aws_ssm_parameter.this : name => p.type }
}

output "versions" {
  description = "Map of parameter name to the number of its version. AWS adds one at every change."
  value       = { for name, p in aws_ssm_parameter.this : name => p.version }
}
