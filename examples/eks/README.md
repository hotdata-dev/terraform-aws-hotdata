# Hotdata on EKS

Test Hotdata on an EKS cluster in your own AWS account.

This creates:

- an EKS cluster (Kubernetes 1.37) with one `m8gd.2xlarge` node;
- a PostgreSQL 17 database on RDS, reachable only from the cluster;
- an S3 bucket for Hotdata's data;
- an IAM role that lets Hotdata use that bucket, and nothing else;
- a VPC for all of it.

Hotdata reaches the bucket with IRSA: an IAM role that Hotdata's Kubernetes
service account assumes, so you never handle access keys.

It costs about $0.70 an hour ($510 a month) in us-east-1 until you tear it
down, plus usage: S3 storage and requests, data transfer, and the NAT
gateway's data processing.

## Before you start

You need:

- the tools listed in [Before you start](../../README.md#before-you-start);
- your license file and registry login, from the
  [Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app;
- AWS credentials that can create VPC, EKS, EC2, IAM, RDS and S3 resources.

## Steps

Run every command in this directory (`examples/eks`).

### 1. Create the AWS resources

```bash
terraform init
terraform apply
```

Type `yes` when Terraform asks. To change a setting, such as the region, see
[Variables](#variables).

Tip: the cluster's API accepts connections from any address by default. To
allow only yours, add `-var 'cluster_endpoint_public_access_cidrs=["203.0.113.7/32"]'`
with your own IP address.

### 2. Connect kubectl to the cluster

```bash
eval "$(terraform output -raw kubeconfig_command)"
kubectl get nodes
```

You should see one node with status `Ready`.

### 3. Install Hotdata

With kubectl connected, open the
[Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app and follow "Using our
Terraform?". Run its commands in this directory: they read this Terraform's
outputs.

## Tear down

```bash
context=$(terraform output -raw kubeconfig_context)
helm --kube-context "$context" -n hotdata uninstall hotdata-core
kubectl --context "$context" delete namespace hotdata
kubectl --context "$context" wait --for=delete pv --all --timeout=10m
eval "$(terraform output -raw kubeconfig_cleanup_command)"
terraform destroy
```

Uninstall Hotdata and delete its namespace before `terraform destroy`.
Kubernetes created Hotdata's disks, so Terraform alone would leave them
behind, still billed. The disks are deleted a little after the namespace, so
the `wait` line holds until they are gone; `terraform destroy` would otherwise
remove the driver that deletes them. It waits for every volume in the cluster,
which is safe because this cluster holds only Hotdata's. The commands name
this cluster's context, so they act on it even if kubectl now points at
another cluster. The `kubeconfig_cleanup_command` line removes this cluster,
and only this one, from your kubectl config. `terraform destroy` then deletes
the database and the bucket's contents.

## Reference

### Variables

Set a variable with `-var name=value` on `terraform apply`, or in a
`terraform.tfvars` file in this directory.

| Variable | Default | What it does |
|---|---|---|
| `region` | `us-east-1` | The AWS region for everything |
| `name` | `hotdata-test` | Prefix for every resource's name |
| `cluster_endpoint_public_access_cidrs` | `["0.0.0.0/0"]` | Who can reach the cluster's API. Set it to your own IP address, for example `["203.0.113.7/32"]` |
| `node_instance_type` | `m8gd.2xlarge` | The node's instance type. It must have a local NVMe disk; see [Instance type](../../README.md#instance-type) |
| `kubernetes_version` | `1.37` | 1.35 or later |
| `namespace` | `hotdata` | The namespace you install Hotdata into |
| `release_name` | `hotdata-core` | The name you give `helm install` |
| `bucket_force_destroy` | `true` | `false` keeps the bucket when you run `terraform destroy` |
| `cache_budget_gib` | sized from the disk | GiB of data Hotdata caches on the node's local disk. 230 on `m8gd.2xlarge` |
| `postgres_instance_class` | `db.t4g.medium` | The database's instance class |

The IAM role trusts only Hotdata's service account in `namespace`, named after
`release_name`. If you install with another namespace or release name, set
both variables to match and run `terraform apply` again first.

### Outputs

See [Outputs](../../README.md#outputs). This variant's own:

| Output | What it is |
|---|---|
| `irsa_role_arn` | The IAM role Hotdata uses for the bucket |
| `cluster_name` | The EKS cluster's name |
| `kubeconfig_context` | This cluster's kubectl context |
| `kubeconfig_cleanup_command` | Removes this cluster from your kubectl config |
| `namespace`, `release_name` | The values the IAM role trusts |
