output "vpc_id" {
  description = "VPC id for the shared runtime scaffold."
  value       = aws_vpc.this.id
}

output "public_subnet_ids" {
  description = "Public subnet ids for the shared runtime scaffold."
  value       = [for subnet in aws_subnet.public : subnet.id]
}

output "service_security_group_id" {
  description = "Security group id shared by scaffolded ECS services."
  value       = aws_security_group.runtime.id
}

output "task_execution_role_arn" {
  description = "Execution role ARN used by the scaffolded ECS tasks."
  value       = aws_iam_role.task_execution.arn
}

output "task_role_arn" {
  description = "Task role ARN used by the scaffolded ECS tasks."
  value       = aws_iam_role.task.arn
}

output "ecs_service_names" {
  description = "ECS service names keyed by deploy component name."
  value       = { for key, service in aws_ecs_service.service : key => service.name }
}

output "ecs_task_definition_arns" {
  description = "Task definition ARNs keyed by deploy component name."
  value       = { for key, task in aws_ecs_task_definition.service : key => task.arn }
}