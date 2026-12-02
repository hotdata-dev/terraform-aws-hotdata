# What the chart's values ask for, one output each, then the values file and
# the commands that use them.

output "region" {
  value = var.region
}

output "cluster_name" {
  value = module.eks.cluster_name
}

output "kubeconfig_command" {
  description = "Points kubectl and helm at the cluster."
  value       = "aws eks update-kubeconfig --region ${var.region} --name ${module.eks.cluster_name}"
}

output "kubeconfig_context" {
  description = "The kubectl context kubeconfig_command creates: aws eks update-kubeconfig names it after the cluster's ARN. Pass it to kubectl --context and helm --kube-context to act on this cluster whatever context is current."
  value       = module.eks.cluster_arn
}

output "kubeconfig_cleanup_command" {
  description = "Removes this cluster's context, cluster and user from your kubeconfig: the entries kubeconfig_command added, which aws eks update-kubeconfig names after the cluster's ARN. Run it before terraform destroy."
  value = join(" && ", [
    for kind in ["context", "cluster", "user"] :
    "kubectl config delete-${kind} ${module.eks.cluster_arn}"
  ])
}

output "namespace" {
  value = var.namespace
}

output "release_name" {
  value = var.release_name
}

output "postgres_host" {
  value = aws_db_instance.postgres.address
}

output "postgres_port" {
  value = aws_db_instance.postgres.port
}

output "postgres_database" {
  value = aws_db_instance.postgres.db_name
}

output "postgres_user" {
  value = aws_db_instance.postgres.username
}

output "postgres_password" {
  description = "Goes into the hotdata-postgres Secret, key password."
  value       = random_password.postgres.result
  sensitive   = true
}

output "bucket" {
  value = aws_s3_bucket.data.id
}

output "irsa_role_arn" {
  description = "For the ServiceAccount annotation eks.amazonaws.com/role-arn."
  value       = aws_iam_role.engine.arn
}

# The same values.yaml the Custom Deployment page in the Hotdata app writes for
# this setup (see ../../modules/helm-values).
module "helm_values" {
  source = "../../modules/helm-values"

  postgres_mode       = "external"
  postgres_host       = aws_db_instance.postgres.address
  postgres_port       = aws_db_instance.postgres.port
  postgres_database   = aws_db_instance.postgres.db_name
  postgres_user       = aws_db_instance.postgres.username
  storage_credentials = "irsa"
  role_arn            = aws_iam_role.engine.arn
  bucket              = aws_s3_bucket.data.id
  region              = var.region
  cache_budget_gib    = local.cache_budget_gib
}

output "helm_values" {
  description = "A values.yaml for this environment: terraform output -raw helm_values > values.yaml"
  value       = module.helm_values.yaml
}
