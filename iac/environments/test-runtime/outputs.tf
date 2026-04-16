output "runtime_vpc_id" {
  description = "VPC id for the test runtime scaffold."
  value       = module.test_runtime.vpc_id
}

output "runtime_public_subnet_ids" {
  description = "Public subnets for the test runtime scaffold."
  value       = module.test_runtime.public_subnet_ids
}

output "runtime_service_security_group_id" {
  description = "Security group id shared by the scaffolded ECS services."
  value       = module.test_runtime.service_security_group_id
}

output "runtime_task_execution_role_arn" {
  description = "Execution role ARN used by the scaffolded ECS tasks."
  value       = module.test_runtime.task_execution_role_arn
}

output "runtime_ecs_service_names" {
  description = "Scaffolded ECS service names keyed by deploy component name."
  value       = module.test_runtime.ecs_service_names
}

output "runtime_ecs_task_definition_arns" {
  description = "Scaffolded ECS task definition ARNs keyed by deploy component name."
  value       = module.test_runtime.ecs_task_definition_arns
}

output "runtime_public_alb_dns_name" {
  description = "DNS name of the shared public ALB when ingress is enabled."
  value       = module.test_runtime.public_alb_dns_name
}

output "runtime_public_component_hostnames" {
  description = "Public hostnames keyed by deploy component name when ingress is enabled."
  value       = module.test_runtime.public_component_hostnames
}