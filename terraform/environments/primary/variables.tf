variable "app_ami_id" {
  description = "AMI ID for the application tier in us-east-1"
  type        = string
}

variable "db_password" {
  description = "Master password for the primary RDS instance"
  type        = string
  sensitive   = true
}
