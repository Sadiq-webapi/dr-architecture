variable "environment" {
  type = string
}

variable "is_primary" {
  description = "true for the primary region's writer DB, false for the DR read replica"
  type        = bool
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "app_security_group_id" {
  type = string
}

variable "instance_class" {
  type    = string
  default = "db.t3.medium"
}

variable "engine" {
  type    = string
  default = "postgres"
}

variable "engine_version" {
  type    = string
  default = "15.4"
}

variable "db_name" {
  type    = string
  default = "appdb"
}

variable "username" {
  type    = string
  default = "appadmin"
}

# Required only when is_primary = true; leave null for the DR replica.
variable "password" {
  type      = string
  default   = null
  sensitive = true
}

# Required only when is_primary = false: the ARN of the primary DB instance to replicate from.
variable "source_db_instance_arn" {
  type    = string
  default = null
}

resource "aws_db_subnet_group" "this" {
  name       = "${var.environment}-db-subnet-group"
  subnet_ids = var.private_subnet_ids

  tags = {
    Environment = var.environment
  }
}

resource "aws_security_group" "db" {
  name_prefix = "${var.environment}-db-"
  vpc_id      = var.vpc_id

  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [var.app_security_group_id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.environment}-db-sg"
    Environment = var.environment
  }
}

# Primary writer instance
resource "aws_db_instance" "primary" {
  count = var.is_primary ? 1 : 0

  identifier             = "${var.environment}-db"
  engine                 = var.engine
  engine_version         = var.engine_version
  instance_class         = var.instance_class
  allocated_storage      = 100
  db_name                = var.db_name
  username               = var.username
  password               = var.password
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]

  backup_retention_period = 7
  backup_window           = "03:00-04:00"
  multi_az                = true
  storage_encrypted       = true
  skip_final_snapshot     = false
  final_snapshot_identifier = "${var.environment}-db-final-snapshot"

  tags = {
    Environment = var.environment
    Role        = "primary"
  }
}

# Cross-region read replica (DR standby) — promoted to primary on failover
resource "aws_db_instance" "replica" {
  count = var.is_primary ? 0 : 1

  identifier             = "${var.environment}-db-replica"
  replicate_source_db    = var.source_db_instance_arn
  instance_class         = var.instance_class
  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.db.id]
  storage_encrypted      = true
  skip_final_snapshot    = true

  tags = {
    Environment = var.environment
    Role        = "dr-replica"
  }
}

output "db_instance_id" {
  value = var.is_primary ? aws_db_instance.primary[0].id : aws_db_instance.replica[0].id
}

output "db_instance_arn" {
  value = var.is_primary ? aws_db_instance.primary[0].arn : aws_db_instance.replica[0].arn
}

output "db_endpoint" {
  value = var.is_primary ? aws_db_instance.primary[0].endpoint : aws_db_instance.replica[0].endpoint
}
