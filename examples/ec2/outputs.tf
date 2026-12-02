# What the chart's values ask for, one output each, then the values file and
# the commands that use them.

output "region" {
  value = var.region
}

output "instance_id" {
  value = aws_instance.hotdata.id
}

output "kubeconfig_command" {
  description = "Writes ./kubeconfig, pointed at https://127.0.0.1:<local_api_port>: run port_forward_command first."
  value       = "aws ssm get-parameter --region ${var.region} --name ${aws_ssm_parameter.kubeconfig.name} --with-decryption --query Parameter.Value --output text > kubeconfig && chmod 600 kubeconfig && kubectl --kubeconfig kubeconfig config set-cluster default --server=https://127.0.0.1:${var.local_api_port} >/dev/null"
}

output "port_forward_command" {
  description = "Forwards localhost:<local_api_port> to the k3s API. Leave it running in its own terminal."
  value       = "aws ssm start-session --region ${var.region} --target ${aws_instance.hotdata.id} --document-name AWS-StartPortForwardingSession --parameters '{\"portNumber\":[\"6443\"],\"localPortNumber\":[\"${var.local_api_port}\"]}'"
}

output "shell_command" {
  description = "A shell on the instance (k3s's kubectl is `sudo k3s kubectl`)."
  value       = "aws ssm start-session --region ${var.region} --target ${aws_instance.hotdata.id}"
}

output "postgres_host" {
  value = local.rds ? aws_db_instance.postgres[0].address : ""
}

output "postgres_port" {
  value = local.rds ? aws_db_instance.postgres[0].port : 0
}

output "postgres_database" {
  value = local.rds ? aws_db_instance.postgres[0].db_name : ""
}

output "postgres_user" {
  value = local.rds ? aws_db_instance.postgres[0].username : ""
}

output "postgres_password" {
  description = "Goes into the hotdata-postgres Secret, key password."
  value       = local.rds ? random_password.postgres[0].result : ""
  sensitive   = true
}

output "bucket" {
  value = aws_s3_bucket.data.id
}

output "storage_access_key_id" {
  description = "Goes into the hotdata-storage Secret, key accessKey."
  value       = aws_iam_access_key.storage.id
  sensitive   = true
}

output "storage_secret_access_key" {
  description = "Goes into the hotdata-storage Secret, key secretKey."
  value       = aws_iam_access_key.storage.secret
  sensitive   = true
}

# The same values.yaml the Custom Deployment page in the Hotdata app writes for
# this setup (see ../../modules/helm-values).
module "helm_values" {
  source = "../../modules/helm-values"

  postgres_mode       = local.rds ? "external" : "bundled"
  postgres_host       = local.rds ? aws_db_instance.postgres[0].address : ""
  postgres_port       = local.rds ? aws_db_instance.postgres[0].port : 5432
  postgres_database   = local.rds ? aws_db_instance.postgres[0].db_name : ""
  postgres_user       = local.rds ? aws_db_instance.postgres[0].username : ""
  storage_credentials = "secret"
  bucket              = aws_s3_bucket.data.id
  region              = var.region
  cache_budget_gib    = local.cache_budget_gib
}

output "helm_values" {
  description = "A values.yaml for this environment: terraform output -raw helm_values > values.yaml"
  value       = module.helm_values.yaml
}
