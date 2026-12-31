variable "image_tag" {
  description = "Tag of the image in ECR to run"
  type        = string
}

resource "aws_ecr_repository" "app" {
  name                 = local.name
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${local.name}"
  retention_in_days = 7
}

# Execution role: lets ECS pull the image, write logs and read the two secrets.
resource "aws_iam_role" "execution" {
  name = "${local.name}-execution"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "execution" {
  role       = aws_iam_role.execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "read_secrets" {
  name = "read-secrets"
  role = aws_iam_role.execution.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "ssm:GetParameters"
      Resource = [aws_ssm_parameter.database_password.arn, aws_ssm_parameter.api_key.arn]
    }]
  })
}

# Infrastructure role: lets ECS create the load balancer, certificate and scaling rules.
resource "aws_iam_role" "infrastructure" {
  name = "${local.name}-infrastructure"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ecs.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "infrastructure" {
  role       = aws_iam_role.infrastructure.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSInfrastructureRoleforExpressGatewayServices"
}

resource "aws_ecs_express_gateway_service" "app" {
  service_name            = local.name
  execution_role_arn      = aws_iam_role.execution.arn
  infrastructure_role_arn = aws_iam_role.infrastructure.arn
  cpu                     = "512"
  memory                  = "1024"
  cpu_architecture        = "ARM64"
  health_check_path       = "/actuator/health"
  wait_for_steady_state   = true

  primary_container {
    image          = "${aws_ecr_repository.app.repository_url}:${var.image_tag}"
    container_port = 8080

    aws_logs_configuration {
      log_group         = aws_cloudwatch_log_group.app.name
      log_stream_prefix = "app"
    }

    environment {
      name  = "SPRING_DATASOURCE_URL"
      value = "jdbc:postgresql://${aws_db_instance.ledger.endpoint}/${aws_db_instance.ledger.db_name}?sslmode=require"
    }

    secret {
      name       = "SPRING_DATASOURCE_PASSWORD"
      value_from = aws_ssm_parameter.database_password.arn
    }

    secret {
      name       = "API_KEY"
      value_from = aws_ssm_parameter.api_key.arn
    }
  }

  # The subnets and scaling metric are the AWS defaults. They are written out
  # because the provider reports an error when AWS fills them in.
  network_configuration {
    security_groups = [aws_security_group.app.id]
    subnets         = data.aws_subnets.default.ids
  }

  scaling_target {
    min_task_count            = 1
    max_task_count            = 1
    auto_scaling_metric       = "AVERAGE_CPU"
    auto_scaling_target_value = 60
  }

  # Keeps the permissions in place until ECS has finished deleting the service.
  depends_on = [
    aws_iam_role_policy_attachment.execution,
    aws_iam_role_policy_attachment.infrastructure,
    aws_iam_role_policy.read_secrets,
  ]
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "service_url" {
  value = aws_ecs_express_gateway_service.app.ingress_paths
}
