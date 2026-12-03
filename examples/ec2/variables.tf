variable "name" {
  description = "Names every resource: the instance, VPC, RDS instance, IAM role and user, and (with the account id and region) the bucket."
  type        = string
  default     = "hotdata-test"
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,23}$", var.name))
    error_message = "name: 3-24 characters of a-z, 0-9 and -, starting with a letter."
  }
}

variable "region" {
  description = "AWS region for everything, the bucket included. The chart's storage.region must match it."
  type        = string
  default     = "us-east-1"
}

variable "tags" {
  description = "Extra tags for every resource, through the provider's default_tags."
  type        = map(string)
  default     = {}
}

variable "vpc_cidr" {
  description = "The VPC's CIDR. Keep it in RFC 1918 space: the engine's egress guard already treats those ranges as private."
  type        = string
  default     = "10.0.0.0/16"
}

# --- the instance -----------------------------------------------------------

variable "instance_type" {
  description = "Must have instance-store NVMe, which holds k3s, pod ephemeral storage (the read cache) and the chart's volumes; plan fails otherwise. m8gd is the family Hotdata's own nodes use; the 2xlarge (8 vCPU, 32 GiB, 474 GB NVMe) fits the engine (up to 8 GiB), the read cache sidecar (up to 6 GiB of memory, and most of the NVMe: 230 GiB by default, see cache_budget_gib), Redis and k3s. Graviton (g) types get the arm64 image."
  type        = string
  default     = "m8gd.2xlarge"
}

variable "root_volume_gb" {
  description = "Root volume (EBS). It holds only the OS: k3s and its data are on the instance-store NVMe."
  type        = number
  default     = 30
  validation {
    condition     = var.root_volume_gb >= 20
    error_message = "root_volume_gb: at least 20."
  }
}

variable "k3s_version" {
  description = "k3s release to install at first boot. The chart refuses to install on Kubernetes older than 1.35. Changing it later does nothing until you replace the instance (terraform apply -replace=module.hotdata.aws_instance.hotdata), which starts a new, empty cluster."
  type        = string
  default     = "v1.36.5+k3s1"
  validation {
    condition     = can(regex("^v1\\.(3[5-9]|[4-9][0-9])\\.[0-9]+\\+k3s[0-9]+$", var.k3s_version))
    error_message = "k3s_version: a k3s release of Kubernetes 1.35 or later, e.g. v1.36.5+k3s1."
  }
}

variable "local_api_port" {
  description = "The port on your machine that port_forward_command forwards to the cluster's API, and that kubeconfig_command points kubectl at. Change it if 6443 is taken, for example by a local Kubernetes such as Docker Desktop's."
  type        = number
  default     = 6443
  validation {
    condition     = var.local_api_port >= 1024 && var.local_api_port <= 65535 && floor(var.local_api_port) == var.local_api_port
    error_message = "local_api_port: a whole number from 1024 to 65535."
  }
}

# --- bucket -----------------------------------------------------------------

variable "bucket_name" {
  description = "Bucket name. Empty: <name>-<account id>-<region>."
  type        = string
  default     = ""
}

variable "bucket_force_destroy" {
  description = "TEST ONLY. true lets `terraform destroy` delete the bucket with every object in it. Set false to keep data."
  type        = bool
  default     = true
}

# --- Postgres ---------------------------------------------------------------

variable "postgres" {
  description = "rds: an RDS instance, the recommended shape (postgres.mode=external). bundled: no RDS; the chart runs Postgres in the release (postgres.mode=bundled), cheaper and quicker to apply but not what production runs."
  type        = string
  default     = "rds"
  validation {
    condition     = contains(["rds", "bundled"], var.postgres)
    error_message = "postgres: rds or bundled."
  }
}

variable "postgres_engine_version" {
  description = "RDS Postgres major version. The chart needs 14 or later."
  type        = string
  default     = "17"
}

variable "postgres_instance_class" {
  type    = string
  default = "db.t4g.medium"
}

variable "postgres_storage_gb" {
  type    = number
  default = 20
}

variable "postgres_database" {
  type    = string
  default = "hotdata"
}

variable "postgres_user" {
  type    = string
  default = "hotdata"
}

# --- chart values -----------------------------------------------------------

variable "cache_budget_gib" {
  description = "GiB of the bucket the read cache keeps on the node's local NVMe (runtimedb.inertia.budget). null: sized from the instance type's NVMe (230 on m8gd.2xlarge); see local.cache_budget_gib."
  type        = number
  default     = null
  validation {
    condition     = var.cache_budget_gib == null || try(var.cache_budget_gib >= 1 && floor(var.cache_budget_gib) == var.cache_budget_gib, false)
    error_message = "cache_budget_gib: null, or a whole number of GiB, at least 1."
  }
}
