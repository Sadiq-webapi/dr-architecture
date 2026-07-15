module "vpc" {
  source      = "../../modules/vpc"
  region      = "us-east-1"
  environment = "primary"
  azs         = ["us-east-1a", "us-east-1b"]
}

module "alb" {
  source            = "../../modules/alb"
  environment       = "primary"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
}

module "app_tier" {
  source                 = "../../modules/app-tier"
  environment            = "primary"
  vpc_id                 = module.vpc.vpc_id
  private_subnet_ids     = module.vpc.private_subnet_ids
  alb_security_group_id  = module.alb.alb_security_group_id
  target_group_arn       = module.alb.target_group_arn
  ami_id                 = var.app_ami_id
  min_size                = 2
  max_size                = 6
  desired_capacity        = 2
}

module "database" {
  source                 = "../../modules/database"
  environment             = "primary"
  is_primary              = true
  vpc_id                  = module.vpc.vpc_id
  private_subnet_ids      = module.vpc.private_subnet_ids
  app_security_group_id   = module.app_tier.app_security_group_id
  password                 = var.db_password
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "db_instance_arn" {
  value = module.database.db_instance_arn
}

output "vpc_id" {
  value = module.vpc.vpc_id
}
