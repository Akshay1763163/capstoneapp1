# ---------- ALB security group: only your allow-listed IP ----------
resource "aws_security_group" "alb" {
  name        = "${var.prefix}-alb-sg"
  description = "ALB - HTTP/HTTPS from allow-list only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "HTTP from allow-list"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = [var.allow_cidr]
  }

  ingress {
    description = "HTTPS from allow-list"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [var.allow_cidr]
  }

  egress {
    description = "All outbound (to tasks)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.prefix}-alb-sg" }
}

# ---------- Task security group: app port only from the ALB SG ----------
resource "aws_security_group" "task" {
  name        = "${var.prefix}-task-sg"
  description = "ECS tasks - app port from ALB SG only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "App port from ALB only"
    from_port       = var.app_port
    to_port         = var.app_port
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    description = "Outbound via NAT (ECR, S3, KMS, Logs)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.prefix}-task-sg" }
}
