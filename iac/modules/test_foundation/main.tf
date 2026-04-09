resource "aws_ecs_cluster" "this" {
  name = "${var.environment_name}-eudi"

  tags = merge(var.tags, {
    Name = "${var.environment_name}-eudi"
  })
}

resource "aws_ecr_repository" "service" {
  for_each = toset(var.service_names)

  name                 = "${var.environment_name}/${each.value}"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}/${each.value}"
  })
}

resource "aws_ecr_lifecycle_policy" "service" {
  for_each = aws_ecr_repository.service

  repository = each.value.name
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Retain the most recent tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["main", "release", "sha"]
          countType     = "imageCountMoreThan"
          countNumber   = 20
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

resource "aws_cloudwatch_log_group" "service" {
  for_each = toset(var.service_names)

  name              = "/${var.environment_name}/${each.value}"
  retention_in_days = var.log_retention_days

  tags = merge(var.tags, {
    Name = "/${var.environment_name}/${each.value}"
  })
}