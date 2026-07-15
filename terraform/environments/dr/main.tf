module "vpc" {
  source      = "../../modules/vpc"
  region      = "us-west-2"
  environment = "dr"
  azs         = ["us-west-2a", "us-west-2b"]
}

module "alb" {
  source            = "../../modules/alb"
  environment       = "dr"
  vpc_id            = module.vpc.vpc_id
  public_subnet_ids = module.vpc.public_subnet_ids
}

module "app_tier" {
  source                 = "../../modules/app-tier"
  environment            = "dr"
  vpc_id                 = module.vpc.vpc_id
  private_subnet_ids     = module.vpc.private_subnet_ids
  alb_security_group_id  = module.alb.alb_security_group_id
  target_group_arn       = module.alb.target_group_arn
  ami_id                 = var.app_ami_id
  # Scaled to zero until failover — the Lambda failover function scales this up.
  min_size                = 0
  max_size                = 6
  desired_capacity        = 0
}

module "database" {
  source                  = "../../modules/database"
  environment              = "dr"
  is_primary               = false
  vpc_id                   = module.vpc.vpc_id
  private_subnet_ids       = module.vpc.private_subnet_ids
  app_security_group_id    = module.app_tier.app_security_group_id
  source_db_instance_arn   = var.primary_db_instance_arn
}

output "alb_dns_name" {
  value = module.alb.alb_dns_name
}

output "alb_zone_id" {
  value = module.alb.alb_zone_id
}

output "asg_name" {
  value = module.app_tier.asg_name
}

output "db_instance_id" {
  value = module.database.db_instance_id
}
