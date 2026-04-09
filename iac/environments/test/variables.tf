variable "aws_region" {
  description = "AWS region for the shared phase-1 test environment."
  type        = string
}

variable "environment_name" {
  description = "Environment name used for resource naming."
  type        = string
  default     = "test"
}

variable "service_names" {
  description = "Phase-1 service identifiers that require registries and logging."
  type        = list(string)
  default = [
    "eudi-srv-issuer-oidc-py",
    "eudi-srv-web-issuing-eudiw-py",
    "eudi-srv-web-issuing-frontend-eudiw-py",
    "av-srv-web-verifier-endpoint-23220-4-kt",
    "eudi-web-verifier"
  ]
}

variable "log_retention_days" {
  description = "CloudWatch log retention for phase-1 services."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Common AWS tags for the phase-1 environment."
  type        = map(string)
  default = {
    managed-by  = "terraform"
    project     = "instechsandbox-eudi"
    environment = "test"
  }
}