# ---------- Look up the image digest from ECR (by git SHA tag) ----------
data "aws_ecr_image" "app" {
  repository_name = aws_ecr_repository.app.name
  image_tag       = var.image_tag
}

locals {
  image_uri = "${aws_ecr_repository.app.repository_url}@${data.aws_ecr_image.app.image_digest}"
}

# ---------- Cluster ----------
resource "aws_ecs_cluster" "main" {
  name = "${var.prefix}-cluster"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

# ---------- Task definition (0.25 vCPU / 0.5 GB) ----------
resource "aws_ecs_task_definition" "app" {
  family                   = "${var.prefix}-app"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "256"
  memory                   = "512"
  execution_role_arn       = aws_iam_role.exec.arn
  task_role_arn            = aws_iam_role.task.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([
    {
      name      = "app"
      image     = local.image_uri
      essential = true

      portMappings = [
        { containerPort = var.app_port, protocol = "tcp" }
      ]

      environment = [
        { name = "EVIDENCE_BUCKET",  value = aws_s3_bucket.evidence.bucket },
        { name = "KMS_KEY_ID",       value = aws_kms_key.evidence.arn },
        { name = "LINK_TTL_SECONDS", value = "300" },
        { name = "CLOUD",            value = "aws" },
        { name = "REGION",           value = var.region },
        { name = "GIT_SHA",          value = var.image_tag },
        { name = "IMAGE_DIGEST",     value = data.aws_ecr_image.app.image_digest },
        { name = "SERVICE_NAME",     value = "${var.prefix}-app" }
      ]

      logConfiguration = {
        logDriver = "awslogs"
        options = {
          "awslogs-group"         = aws_cloudwatch_log_group.app.name
          "awslogs-region"        = var.region
          "awslogs-stream-prefix" = "app"
        }
      }
    }
  ])
}

# ---------- Service: 2 tasks in private subnets behind the ALB ----------
resource "aws_ecs_service" "app" {
  name                              = "${var.prefix}-svc"
  cluster                           = aws_ecs_cluster.main.id
  task_definition                   = aws_ecs_task_definition.app.arn
  desired_count                     = 2
  launch_type                       = "FARGATE"
  health_check_grace_period_seconds = 60

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.task.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.app.arn
    container_name   = "app"
    container_port   = var.app_port
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  depends_on = [aws_lb_listener.http]
}

output "cluster_name" {
  value = aws_ecs_cluster.main.name
}

output "service_name" {
  value = aws_ecs_service.app.name
}

output "image_uri" {
  value = local.image_uri
}
