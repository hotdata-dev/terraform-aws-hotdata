# See ../../modules/eks. This root adds the provider and re-exports the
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
  source = "../../modules/eks"

  name                                 = var.name
  region                               = var.region
  kubernetes_version                   = var.kubernetes_version
  cluster_endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs
  vpc_cidr                             = var.vpc_cidr
  node_instance_type                   = var.node_instance_type
  node_count                           = var.node_count
  node_root_volume_gb                  = var.node_root_volume_gb
  namespace                            = var.namespace
  release_name                         = var.release_name
  bucket_name                          = var.bucket_name
  bucket_force_destroy                 = var.bucket_force_destroy
  postgres_engine_version              = var.postgres_engine_version
  postgres_instance_class              = var.postgres_instance_class
  postgres_storage_gb                  = var.postgres_storage_gb
  postgres_database                    = var.postgres_database
  postgres_user                        = var.postgres_user
  cache_budget_gib                     = var.cache_budget_gib
}
