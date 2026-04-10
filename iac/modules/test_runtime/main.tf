data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  component_names = sort(keys(var.component_image_refs))
  distinct_ports = distinct([
    for component_name in local.component_names : var.component_ports[component_name]
    if contains(keys(var.component_ports), component_name)
  ])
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

resource "aws_vpc_security_group_ingress_rule" "service" {
  for_each = {
    for port in local.distinct_ports : tostring(port) => port
  }

  security_group_id = aws_security_group.runtime.id
  cidr_ipv4         = var.ingress_cidrs[0]
  from_port         = each.value
  to_port           = each.value
  ip_protocol       = "tcp"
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
          awslogs-region        = split(":", aws_iam_role.task.arn)[3]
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

  depends_on = [aws_iam_service_linked_role.ecs]

  name                   = "${var.environment_name}-${each.key}"
  cluster                = var.ecs_cluster_name
  task_definition        = aws_ecs_task_definition.service[each.key].arn
  desired_count          = lookup(var.desired_counts, each.key, 0)
  launch_type            = "FARGATE"
  enable_execute_command = false

  network_configuration {
    assign_public_ip = true
    subnets          = [for subnet in aws_subnet.public : subnet.id]
    security_groups  = [aws_security_group.runtime.id]
  }

  tags = merge(var.tags, {
    Name = "${var.environment_name}-${each.key}"
  })
}