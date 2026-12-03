variable "name" {
  description = "Names every resource: the cluster, VPC, RDS instance, IAM roles and (with the account id and region) the bucket."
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

# --- cluster ----------------------------------------------------------------

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Default: the newest in EKS standard support (`aws eks describe-cluster-versions --status STANDARD_SUPPORT`). The chart refuses to install on anything older than 1.35."
  type        = string
  default     = "1.37"
  validation {
    condition     = can(regex("^1\\.(3[5-9]|[4-9][0-9])$", var.kubernetes_version))
    error_message = "kubernetes_version: 1.35 or later (the chart's minimum), as <major>.<minor>."
  }
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDRs that may reach the cluster's API endpoint. Set this to your own address, e.g. [\"203.0.113.7/32\"]."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "vpc_cidr" {
  description = "The VPC's CIDR. Keep it in RFC 1918 space: the engine's egress guard already treats those ranges as private."
  type        = string
  default     = "10.0.0.0/16"
}

variable "node_instance_type" {
  description = "Node instance type. It must have instance-store NVMe, which holds the read cache (plan fails otherwise). m8gd is the family Hotdata's own nodes use; the 2xlarge (8 vCPU, 32 GiB, 474 GB NVMe) fits the engine (up to 8 GiB), the read cache sidecar (up to 6 GiB of memory, and most of the NVMe: 230 GiB by default, see cache_budget_gib), Redis and the add-ons. Graviton (g) types get the arm64 node image."
  type        = string
  default     = "m8gd.2xlarge"
}

variable "node_count" {
  description = "Nodes in the node group. The engine runs one replica, so one node is enough to test."
  type        = number
  default     = 1
}

variable "node_root_volume_gb" {
  description = "Node root volume (EBS). It holds only the OS: images, logs and pod ephemeral storage are on the instance-store NVMe."
  type        = number
  default     = 50
  validation {
    condition     = var.node_root_volume_gb >= 20
    error_message = "node_root_volume_gb: at least 20."
  }
}

# --- chart release ----------------------------------------------------------

variable "namespace" {
  description = "Namespace you will install the chart into. The engine's IAM role trusts only the ServiceAccount in it."
  type        = string
  default     = "hotdata"
}

variable "release_name" {
  description = "Helm release name you will use. It decides the ServiceAccount's name, which the IAM role trusts."
  type        = string
  default     = "hotdata-core"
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
