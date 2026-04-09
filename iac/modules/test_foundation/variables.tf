variable "environment_name" {
  description = "Environment name prefix used for shared resources."
  type        = string
}

variable "service_names" {
  description = "Service identifiers that need ECR repositories and log groups."
  type        = list(string)
}

variable "log_retention_days" {
  description = "CloudWatch log retention for service log groups."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Common tags applied to all supported resources."
  type        = map(string)
  default     = {}
}