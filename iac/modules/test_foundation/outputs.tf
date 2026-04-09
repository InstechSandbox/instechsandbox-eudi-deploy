output "ecs_cluster_name" {
  description = "Name of the shared ECS cluster for the environment."
  value       = aws_ecs_cluster.this.name
}

output "ecr_repository_names" {
  description = "ECR repository names created for service publication."
  value       = { for key, repo in aws_ecr_repository.service : key => repo.name }
}

output "cloudwatch_log_group_names" {
  description = "CloudWatch log groups created for service workloads."
  value       = { for key, group in aws_cloudwatch_log_group.service : key => group.name }
}