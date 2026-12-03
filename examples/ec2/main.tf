# See ../../modules/ec2. This root adds the provider and re-exports the
# module's outputs.

provider "aws" {
  region = var.region

  default_tags {
    tags = merge(var.tags, {
      ManagedBy   = "terraform"
      Environment = var.name
    })
  }
}

module "hotdata" {
  source = "../../modules/ec2"

  name                    = var.name
  region                  = var.region
  vpc_cidr                = var.vpc_cidr
  instance_type           = var.instance_type
  root_volume_gb          = var.root_volume_gb
  k3s_version             = var.k3s_version
  local_api_port          = var.local_api_port
  bucket_name             = var.bucket_name
  bucket_force_destroy    = var.bucket_force_destroy
  postgres                = var.postgres
  postgres_engine_version = var.postgres_engine_version
  postgres_instance_class = var.postgres_instance_class
  postgres_storage_gb     = var.postgres_storage_gb
  postgres_database       = var.postgres_database
  postgres_user           = var.postgres_user
  cache_budget_gib        = var.cache_budget_gib
}
