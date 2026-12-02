# The hotdata-core values.yaml both stacks print as helm_values.
#
# It must be, byte for byte, what the Custom Deployment page in the Hotdata
# app writes for the same answers, so that a customer who used this Terraform
# and one who filled in the page get the same file. The rules both follow:
#
# - A header comment naming the Secrets the file expects, then a blank line
#   between top-level keys, in the order image, runtimedb, serviceAccount
#   (IRSA only), postgres, redis, storage.
# - A string is written plain when YAML reads it back as that same string,
#   single-quoted otherwise (local.quoted below).
# - runtimedb.inertia only when the cache budget is not the chart's 12 GiB;
#   its volume is the budget plus about 5%, at least 1 GiB.
#
# ../../tests/values.sh renders this module for each fixture in
# ../../tests/fixtures/ and compares; the page's own tests check it against
# copies of the same files. Change both at once.

terraform {
  required_version = ">= 1.10"
}

variable "postgres_mode" {
  description = "external (RDS, password in the hotdata-postgres Secret) or bundled (Postgres in the release)."
  type        = string
  validation {
    condition     = contains(["external", "bundled"], var.postgres_mode)
    error_message = "postgres_mode: external or bundled."
  }
}

variable "postgres_host" {
  type    = string
  default = ""
}

variable "postgres_port" {
  type    = number
  default = 5432
}

variable "postgres_database" {
  type    = string
  default = ""
}

variable "postgres_user" {
  type    = string
  default = ""
}

variable "storage_credentials" {
  description = "irsa (the ServiceAccount's IAM role) or secret (keys in the hotdata-storage Secret)."
  type        = string
  validation {
    condition     = contains(["irsa", "secret"], var.storage_credentials)
    error_message = "storage_credentials: irsa or secret."
  }
}

variable "role_arn" {
  type    = string
  default = ""
}

variable "bucket" {
  type = string
}

variable "region" {
  type = string
}

variable "cache_budget_gib" {
  type    = number
  default = 12
}

locals {
  # The page's rule (plainSafe): plain when it starts with a letter, holds
  # only these characters, does not end in ":", and is not a word YAML 1.1
  # reads as a boolean or null; otherwise single-quoted with ' doubled.
  strings = {
    postgres_host     = var.postgres_host
    postgres_database = var.postgres_database
    postgres_user     = var.postgres_user
    role_arn          = var.role_arn
    bucket            = var.bucket
    region            = var.region
  }
  quoted = {
    for k, s in local.strings : k => (
      can(regex("^[A-Za-z][A-Za-z0-9._/@+:-]*$", s)) && !endswith(s, ":") &&
      !can(regex("^(?i)(true|false|yes|no|on|off|y|n|null)$", s))
      ? s : "'${replace(s, "'", "''")}'"
    )
  }

  secrets = concat(
    ["hotdata-registry"],
    var.postgres_mode == "external" ? ["hotdata-postgres"] : [],
    var.storage_credentials == "secret" ? ["hotdata-storage"] : [],
  )

  yaml = templatefile("${path.module}/values.yaml.tftpl", {
    secrets             = join(", ", local.secrets)
    postgres_mode       = var.postgres_mode
    postgres_port       = var.postgres_port
    storage_credentials = var.storage_credentials
    q                   = local.quoted
    cache_budget_gib    = var.cache_budget_gib
    cache_limit_gib     = var.cache_budget_gib + max(1, ceil(var.cache_budget_gib * 0.05))
  })
}

output "yaml" {
  value = local.yaml
}
