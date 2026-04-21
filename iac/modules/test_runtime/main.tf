data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  component_names        = sort(keys(var.component_image_refs))
  public_ingress_enabled = var.public_ingress_enabled && var.public_base_domain != "" && var.public_hosted_zone_id != ""
  private_dns_namespace  = "${var.environment_name}.runtime.internal"
  distinct_ports = distinct([
    for component_name in local.component_names : var.component_ports[component_name]
    if contains(keys(var.component_ports), component_name)
  ])
  component_priority_map = {
    for index, component_name in local.component_names : component_name => index + 100
  }
  component_environment_lists = {
    for component_name in local.component_names : component_name => [
      for env_name in sort(keys(lookup(var.component_environment_variables, component_name, {}))) : {
        name  = env_name
        value = lookup(lookup(var.component_environment_variables, component_name, {}), env_name, "")
      }
    ]
  }
  component_secret_lists = {
    for component_name in local.component_names : component_name => [
      for secret_name in sort(keys(lookup(var.component_secret_references, component_name, {}))) : {
        name      = secret_name
        valueFrom = lookup(lookup(var.component_secret_references, component_name, {}), secret_name, "")
      }
    ]
  }
  component_public_hostnames = {
    for component_name in local.component_names :
    component_name => "${lookup(var.component_public_subdomains, component_name, component_name)}.${var.public_base_domain}"
  }
  component_health_check_paths = {
    for component_name in local.component_names :
    component_name => lookup(var.component_health_check_paths, component_name, "/")
  }
}

resource "aws_service_discovery_private_dns_namespace" "runtime" {
  name        = local.private_dns_namespace
  description = "Private DNS namespace for the shared ECS runtime scaffold"
  vpc         = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-private-dns"
  })
}

resource "aws_service_discovery_service" "component" {
  for_each = var.component_image_refs

  name = "${var.environment_name}-${each.key}"

  dns_config {
    namespace_id = aws_service_discovery_private_dns_namespace.runtime.id

    dns_records {
      ttl  = 10
      type = "A"
    }

    routing_policy = "MULTIVALUE"
  }

  health_check_custom_config {
    failure_threshold = 1
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-${each.key}-discovery"
  })
}

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-vpc"
  })
}

resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-igw"
  })
}

resource "aws_subnet" "public" {
  for_each = {
    for index, cidr in var.public_subnet_cidrs : index => cidr
  }

  vpc_id                  = aws_vpc.this.id
  cidr_block              = each.value
  availability_zone       = data.aws_availability_zones.available.names[tonumber(each.key)]
  map_public_ip_on_launch = true

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-public-${tonumber(each.key) + 1}"
  })
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.this.id
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-public"
  })
}

resource "aws_route_table_association" "public" {
  for_each = aws_subnet.public

  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_security_group" "runtime" {
  name        = "${var.environment_name}-runtime-services"
  description = "Shared security group for the low-cost ECS runtime scaffold"
  vpc_id      = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-services"
  })
}

resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.runtime.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "service_cidr" {
  for_each = local.public_ingress_enabled ? {} : {
    for port in local.distinct_ports : tostring(port) => port
  }

  security_group_id = aws_security_group.runtime.id
  cidr_ipv4         = var.ingress_cidrs[0]
  from_port         = each.value
  to_port           = each.value
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "service_runtime" {
  for_each = {
    for port in local.distinct_ports : tostring(port) => port
  }

  security_group_id            = aws_security_group.runtime.id
  referenced_security_group_id = aws_security_group.runtime.id
  from_port                    = each.value
  to_port                      = each.value
  ip_protocol                  = "tcp"
}

resource "aws_security_group" "public_alb" {
  count = local.public_ingress_enabled ? 1 : 0

  name        = "${var.environment_name}-runtime-public-alb"
  description = "Shared public ALB security group for the runtime scaffold"
  vpc_id      = aws_vpc.this.id

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-public-alb"
  })
}

resource "aws_vpc_security_group_egress_rule" "public_alb_all" {
  count = local.public_ingress_enabled ? 1 : 0

  security_group_id = aws_security_group.public_alb[0].id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_vpc_security_group_ingress_rule" "public_alb_http" {
  count = local.public_ingress_enabled ? 1 : 0

  security_group_id = aws_security_group.public_alb[0].id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "public_alb_https" {
  count = local.public_ingress_enabled ? 1 : 0

  security_group_id = aws_security_group.public_alb[0].id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_ingress_rule" "service_alb" {
  for_each = local.public_ingress_enabled ? {
    for port in local.distinct_ports : tostring(port) => port
  } : {}

  security_group_id            = aws_security_group.runtime.id
  referenced_security_group_id = aws_security_group.public_alb[0].id
  from_port                    = each.value
  to_port                      = each.value
  ip_protocol                  = "tcp"
}

resource "aws_acm_certificate" "public" {
  count = local.public_ingress_enabled && var.public_certificate_arn == "" ? 1 : 0

  domain_name               = local.component_public_hostnames[local.component_names[0]]
  subject_alternative_names = [for component_name in slice(local.component_names, 1, length(local.component_names)) : local.component_public_hostnames[component_name]]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-public"
  })
}

resource "aws_route53_record" "public_certificate_validation" {
  for_each = local.public_ingress_enabled && var.public_certificate_arn == "" ? {
    for option in aws_acm_certificate.public[0].domain_validation_options : option.domain_name => {
      name   = option.resource_record_name
      record = option.resource_record_value
      type   = option.resource_record_type
    }
  } : {}

  zone_id = var.public_hosted_zone_id
  name    = each.value.name
  type    = each.value.type
  ttl     = 60
  records = [each.value.record]
}

resource "aws_acm_certificate_validation" "public" {
  count = local.public_ingress_enabled && var.public_certificate_arn == "" ? 1 : 0

  certificate_arn         = aws_acm_certificate.public[0].arn
  validation_record_fqdns = [for record in aws_route53_record.public_certificate_validation : record.fqdn]
}

resource "aws_lb" "public" {
  count = local.public_ingress_enabled ? 1 : 0

  name               = "${var.environment_name}-runtime-public"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.public_alb[0].id]
  subnets            = [for subnet in aws_subnet.public : subnet.id]

  tags = merge(var.tags, {
    Name = "${var.environment_name}-runtime-public"
  })
}

resource "aws_lb_target_group" "service" {
  for_each = local.public_ingress_enabled ? var.component_image_refs : {}

  name        = "${substr(var.environment_name, 0, 8)}-${substr(replace(each.key, "-", ""), 0, 12)}-tg"
  port        = var.component_ports[each.key]
  protocol    = "HTTP"
  target_type = "ip"
  vpc_id      = aws_vpc.this.id

  health_check {
    enabled             = true
    healthy_threshold   = 2
    unhealthy_threshold = 3
    interval            = 30
    timeout             = 6
    matcher             = "200-399"
    path                = local.component_health_check_paths[each.key]
    protocol            = "HTTP"
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-${each.key}-tg"
  })
}

resource "aws_lb_listener" "http" {
  count = local.public_ingress_enabled ? 1 : 0

  load_balancer_arn = aws_lb.public[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  count = local.public_ingress_enabled ? 1 : 0

  load_balancer_arn = aws_lb.public[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.public_certificate_arn != "" ? var.public_certificate_arn : aws_acm_certificate_validation.public[0].certificate_arn

  default_action {
    type = "fixed-response"

    fixed_response {
      content_type = "text/plain"
      message_body = "unknown runtime host"
      status_code  = "404"
    }
  }
}

resource "aws_lb_listener_rule" "service" {
  for_each = local.public_ingress_enabled ? var.component_image_refs : {}

  listener_arn = aws_lb_listener.https[0].arn
  priority     = local.component_priority_map[each.key]

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.service[each.key].arn
  }

  condition {
    host_header {
      values = [local.component_public_hostnames[each.key]]
    }
  }
}

resource "aws_route53_record" "public_alias" {
  for_each = local.public_ingress_enabled ? var.component_image_refs : {}

  zone_id = var.public_hosted_zone_id
  name    = local.component_public_hostnames[each.key]
  type    = "A"

  alias {
    name                   = aws_lb.public[0].dns_name
    zone_id                = aws_lb.public[0].zone_id
    evaluate_target_health = true
  }
}

resource "aws_iam_role" "task_execution" {
  name = "${var.environment_name}-ecs-task-execution"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(var.tags, {
    Name = "${var.environment_name}-ecs-task-execution"
  })
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "task_execution_runtime_parameters" {
  name = "${var.environment_name}-ecs-task-execution-runtime-parameters"
  role = aws_iam_role.task_execution.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ssm:GetParameters",
          "ssm:GetParameter"
        ]
        Resource = "arn:aws:ssm:${var.aws_region}:*:parameter/${var.environment_name}/runtime/*"
      },
      {
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "*"
        Condition = {
          StringEquals = {
            "kms:ViaService" = "ssm.${var.aws_region}.amazonaws.com"
          }
        }
      }
    ]
  })
}

resource "aws_iam_role" "task" {
  name = "${var.environment_name}-ecs-task"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ecs-tasks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = merge(var.tags, {
    Name = "${var.environment_name}-ecs-task"
  })
}

resource "aws_iam_service_linked_role" "ecs" {
  aws_service_name = "ecs.amazonaws.com"
  description      = "Service-linked role required for ECS service management"
}

resource "aws_ecs_task_definition" "service" {
  for_each = var.component_image_refs

  family                   = "${var.environment_name}-${each.key}"
  network_mode             = "awsvpc"
  requires_compatibilities = ["FARGATE"]
  cpu                      = tostring(var.task_cpu)
  memory                   = tostring(var.task_memory)
  execution_role_arn       = aws_iam_role.task_execution.arn
  task_role_arn            = aws_iam_role.task.arn

  container_definitions = jsonencode([
    {
      name      = each.key
      image     = each.value
      essential = true
      portMappings = [
        {
          containerPort = var.component_ports[each.key]
          hostPort      = var.component_ports[each.key]
          protocol      = "tcp"
        }
      ]
      logConfiguration = {
        logDriver = "awslogs"
        options = {
          awslogs-group         = var.component_log_group_names[each.key]
          awslogs-region        = var.aws_region
          awslogs-stream-prefix = each.key
        }
      }
      environment = local.component_environment_lists[each.key]
      secrets     = local.component_secret_lists[each.key]
    }
  ])

  tags = merge(var.tags, {
    Name = "${var.environment_name}-${each.key}"
  })
}

resource "aws_ecs_service" "service" {
  for_each = var.component_image_refs

  health_check_grace_period_seconds = local.public_ingress_enabled ? (each.key == "verifier-backend" ? 240 : 120) : null

  depends_on = [aws_iam_service_linked_role.ecs, aws_lb_listener.http, aws_lb_listener.https]

  name                   = "${var.environment_name}-${each.key}"
  cluster                = var.ecs_cluster_name
  task_definition        = aws_ecs_task_definition.service[each.key].arn
  desired_count          = lookup(var.desired_counts, each.key, 0)
  launch_type            = "FARGATE"
  enable_execute_command = false

  dynamic "load_balancer" {
    for_each = local.public_ingress_enabled ? [each.key] : []

    content {
      target_group_arn = aws_lb_target_group.service[load_balancer.value].arn
      container_name   = load_balancer.value
      container_port   = var.component_ports[load_balancer.value]
    }
  }

  network_configuration {
    assign_public_ip = true
    subnets          = [for subnet in aws_subnet.public : subnet.id]
    security_groups  = [aws_security_group.runtime.id]
  }

  service_registries {
    registry_arn = aws_service_discovery_service.component[each.key].arn
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-${each.key}"
  })
}