# Every output of the module, under the same name.

output "region" {
  value = module.hotdata.region
}

output "cluster_name" {
  value = module.hotdata.cluster_name
}

output "kubeconfig_command" {
  description = "Points kubectl and helm at the cluster."
  value       = module.hotdata.kubeconfig_command
}

output "kubeconfig_context" {
  description = "The kubectl context kubeconfig_command creates: aws eks update-kubeconfig names it after the cluster's ARN. Pass it to kubectl --context and helm --kube-context to act on this cluster whatever context is current."
  value       = module.hotdata.kubeconfig_context
}

output "kubeconfig_cleanup_command" {
  description = "Removes this cluster's context, cluster and user from your kubeconfig: the entries kubeconfig_command added, which aws eks update-kubeconfig names after the cluster's ARN. Run it before terraform destroy."
  value       = module.hotdata.kubeconfig_cleanup_command
}

output "namespace" {
  value = module.hotdata.namespace
}

output "release_name" {
  value = module.hotdata.release_name
}

output "postgres_host" {
  value = module.hotdata.postgres_host
}

output "postgres_port" {
  value = module.hotdata.postgres_port
}

output "postgres_database" {
  value = module.hotdata.postgres_database
}

output "postgres_user" {
  value = module.hotdata.postgres_user
}

output "postgres_password" {
  description = "Goes into the hotdata-postgres Secret, key password."
  value       = module.hotdata.postgres_password
  sensitive   = true
}

output "bucket" {
  value = module.hotdata.bucket
}

output "irsa_role_arn" {
  description = "For the ServiceAccount annotation eks.amazonaws.com/role-arn."
  value       = module.hotdata.irsa_role_arn
}

output "helm_values" {
  description = "A values.yaml for this environment: terraform output -raw helm_values > values.yaml"
  value       = module.hotdata.helm_values
}
