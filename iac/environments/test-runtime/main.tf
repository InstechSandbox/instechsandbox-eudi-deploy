data "terraform_remote_state" "foundation" {
  backend = "s3"

  config = {
    bucket = var.foundation_state_bucket
    key    = var.foundation_state_key
    region = var.foundation_state_region
  }
}

locals {
  component_log_group_names = {
    for component_name, service_name in var.component_service_names :
    component_name => lookup(
      data.terraform_remote_state.foundation.outputs.cloudwatch_log_group_names,
      service_name,
      "/${var.environment_name}/${service_name}"
    )
  }
}

module "test_runtime" {
  source = "../../modules/test_runtime"

  environment_name                = var.environment_name
  aws_region                      = var.aws_region
  ecs_cluster_name                = data.terraform_remote_state.foundation.outputs.ecs_cluster_name
  component_image_refs            = var.component_image_refs
  component_environment_variables = var.component_environment_variables
  component_secret_references     = var.component_secret_references
  component_ports                 = var.component_ports
  component_log_group_names       = local.component_log_group_names
  public_ingress_enabled          = var.public_ingress_enabled
  public_base_domain              = var.public_base_domain
  public_hosted_zone_id           = var.public_hosted_zone_id
  public_certificate_arn          = var.public_certificate_arn
  component_public_subdomains     = var.component_public_subdomains
  component_health_check_paths    = var.component_health_check_paths
  desired_counts                  = var.desired_counts
  task_cpu                        = var.task_cpu
  task_memory                     = var.task_memory
  vpc_cidr                        = var.vpc_cidr
  public_subnet_cidrs             = var.public_subnet_cidrs
  ingress_cidrs                   = var.ingress_cidrs
  tags                            = var.tags
}