resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.prefix}"
  retention_in_days = 7
}

output "log_group" {
  value = aws_cloudwatch_log_group.app.name
}
