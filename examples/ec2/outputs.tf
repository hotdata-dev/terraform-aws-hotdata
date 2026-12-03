# Every output of the module, under the same name.

output "region" {
  value = module.hotdata.region
}

output "instance_id" {
  value = module.hotdata.instance_id
}

output "kubeconfig_command" {
  description = "Writes ./kubeconfig, pointed at https://127.0.0.1:<local_api_port>: run port_forward_command first."
  value       = module.hotdata.kubeconfig_command
}

output "port_forward_command" {
  description = "Forwards localhost:<local_api_port> to the k3s API. Leave it running in its own terminal."
  value       = module.hotdata.port_forward_command
}

output "shell_command" {
  description = "A shell on the instance (k3s's kubectl is `sudo k3s kubectl`)."
  value       = module.hotdata.shell_command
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

output "storage_access_key_id" {
  description = "Goes into the hotdata-storage Secret, key accessKey."
  value       = module.hotdata.storage_access_key_id
  sensitive   = true
}

output "storage_secret_access_key" {
  description = "Goes into the hotdata-storage Secret, key secretKey."
  value       = module.hotdata.storage_secret_access_key
  sensitive   = true
}

output "helm_values" {
  description = "A values.yaml for this environment: terraform output -raw helm_values > values.yaml"
  value       = module.hotdata.helm_values
}
