output "names" {
  description = "Map of parameter name to the name in AWS."
  value       = module.ssm_parameter.names
}

output "versions" {
  description = "Map of parameter name to the number of its version."
  value       = module.ssm_parameter.versions
}
