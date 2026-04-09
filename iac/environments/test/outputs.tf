output "ecs_cluster_name" {
  description = "Shared ECS cluster name for the phase-1 test environment."
  value       = module.test_foundation.ecs_cluster_name
}

output "ecr_repository_names" {
  description = "ECR repositories expected by the application publication workflows."
  value       = module.test_foundation.ecr_repository_names
}

output "cloudwatch_log_group_names" {
  description = "CloudWatch log groups reserved for the initial service workloads."
  value       = module.test_foundation.cloudwatch_log_group_names
}