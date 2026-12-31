output "names" {
  description = "Map of parameter name to the name in AWS."
  value       = module.ssm_parameter.names
}

output "role_names" {
  description = "Map of role name to the name of the role in AWS."
  value       = module.iam_role.names
}

output "types" {
  description = "Map of parameter name to its type."
  value       = module.ssm_parameter.types
}

output "versions" {
  description = "Map of parameter name to the number of its version."
  value       = module.ssm_parameter.versions
}
