variable "environment_name" {
  description = "Environment name prefix used for shared resources."
  type        = string
}

variable "ecs_cluster_name" {
  description = "Shared ECS cluster name created by the foundation root."
  type        = string
}

variable "component_image_refs" {
  description = "Immutable image references keyed by deploy component name."
  type        = map(string)
  default     = {}
}

variable "component_ports" {
  description = "Container ports keyed by deploy component name."
  type        = map(number)
}

variable "component_log_group_names" {
  description = "CloudWatch log group names keyed by deploy component name."
  type        = map(string)
}

variable "component_environment_variables" {
  description = "Plain environment variables keyed by deploy component name and then variable name."
  type        = map(map(string))
  default     = {}
}

variable "component_secret_references" {
  description = "Secret references keyed by deploy component name and then variable name. Values should be SSM parameter names or ARNs."
  type        = map(map(string))
  default     = {}
}

variable "desired_counts" {
  description = "Desired ECS service counts keyed by deploy component name."
  type        = map(number)
  default     = {}
}

variable "task_cpu" {
  description = "Fargate task CPU units used by the runtime scaffold."
  type        = number
  default     = 256
}

variable "task_memory" {
  description = "Fargate task memory in MiB used by the runtime scaffold."
  type        = number
  default     = 512
}

variable "vpc_cidr" {
  description = "CIDR block for the shared test runtime VPC."
  type        = string
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs for the shared test runtime VPC."
  type        = list(string)
}

variable "ingress_cidrs" {
  description = "CIDRs allowed to reach the runtime scaffold service ports."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "tags" {
  description = "Common AWS tags applied to runtime scaffold resources."
  type        = map(string)
  default     = {}
}