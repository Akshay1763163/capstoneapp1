variable "region" {
  type    = string
  default = "eu-west-1"
}

variable "prefix" {
  type    = string
  default = "cap04-akshay"
}

variable "app_port" {
  type    = number
  default = 8080
}

variable "allow_cidr" {
  description = "Admin / assessor IP allowed to reach the ALB"
  type        = string
  default     = "95.154.195.32/32"
}

variable "image_tag" {
  description = "Git SHA tag of the image in ECR"
  type        = string
  default     = "04d314d"
}

variable "alert_email" {
  description = "Email address for CloudWatch alerts"
  type        = string
}
