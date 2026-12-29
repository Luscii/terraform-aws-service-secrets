output "container_definition" {
  value       = module.service_secrets.container_definition
  description = "Secrets and parameters for the ECS container definition"
}

output "iam_policy_document" {
  value       = module.service_secrets.iam_policy_document
  description = "Policy for the task execution role"
}
