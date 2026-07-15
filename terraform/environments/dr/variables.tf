variable "app_ami_id" {
  description = "AMI ID for the application tier in us-west-2"
  type        = string
}

variable "primary_db_instance_arn" {
  description = "ARN of the primary region's RDS instance to replicate from (output of the primary environment apply)"
  type        = string
}
