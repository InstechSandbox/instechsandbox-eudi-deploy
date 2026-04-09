module "test_foundation" {
  source = "../../modules/test_foundation"

  environment_name   = var.environment_name
  service_names      = var.service_names
  log_retention_days = var.log_retention_days
  tags               = var.tags
}