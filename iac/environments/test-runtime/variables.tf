variable "aws_region" {
  description = "AWS region for the shared phase-1 test runtime scaffold."
  type        = string
}

variable "foundation_state_bucket" {
  description = "S3 bucket holding the foundation Terraform state."
  type        = string
}

variable "foundation_state_key" {
  description = "S3 object key for the foundation Terraform state."
  type        = string
  default     = "iac/environments/test/terraform.tfstate"
}

variable "foundation_state_region" {
  description = "AWS region of the foundation Terraform state backend."
  type        = string
}

variable "environment_name" {
  description = "Environment name used for resource naming."
  type        = string
  default     = "test"
}

variable "component_service_names" {
  description = "Mapping from deploy component names to service repository identifiers."
  type        = map(string)
  default = {
    issuer-auth-server = "eudi-srv-issuer-oidc-py"
    issuer-backend     = "eudi-srv-web-issuing-eudiw-py"
    issuer-frontend    = "eudi-srv-web-issuing-frontend-eudiw-py"
    verifier-backend   = "av-srv-web-verifier-endpoint-23220-4-kt"
    verifier-ui        = "eudi-web-verifier"
  }
}

variable "component_image_refs" {
  description = "Immutable image references keyed by deploy component name."
  type        = map(string)
  default     = {}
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

variable "component_ports" {
  description = "Container ports keyed by deploy component name."
  type        = map(number)
  default = {
    issuer-auth-server = 5000
    issuer-backend     = 5000
    issuer-frontend    = 5000
    verifier-backend   = 8080
    verifier-ui        = 4300
  }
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
  default     = "10.42.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "Public subnet CIDRs for the shared test runtime VPC."
  type        = list(string)
  default     = ["10.42.0.0/24", "10.42.1.0/24"]
}

variable "ingress_cidrs" {
  description = "CIDRs allowed to reach the scaffolded service ports."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "tags" {
  description = "Common AWS tags for the runtime scaffold."
  type        = map(string)
  default = {
    managed-by  = "terraform"
    project     = "instechsandbox-eudi"
    environment = "test"
    layer       = "runtime-scaffold"
  }
}