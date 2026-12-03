# terraform-aws-hotdata

Run Hotdata self-hosted in your own AWS account. This Terraform creates the
AWS resources Hotdata needs, so you can test an install end to end. Once the
infrastructure is up, open the
[Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the
Hotdata app for the steps to install the Helm chart.

## Choose a variant

| | [EKS](examples/eks/README.md)                                              | [Single EC2 instance](examples/ec2/README.md)                                           |
|---|----------------------------------------------------------------------------|-----------------------------------------------------------------------------------------|
| Creates | An EKS cluster with one node, a PostgreSQL database (RDS) and an S3 bucket | One EC2 instance running Kubernetes (k3s), a PostgreSQL database (RDS) and an S3 bucket |
| Cost, about | \$510 a month ($0.70 an hour), plus usage                                  | \$395 a month ($0.54 an hour), plus usage                                               |
| Pick it when | You will run Hotdata on EKS in production                                  | You want a cheaper, simpler test                                                        |

Costs are on-demand prices in us-east-1, for the resources that bill by the
hour. You pay them only while the resources exist, so a day costs about 1/30
of the monthly figure. Usage is billed on top: S3 storage and requests, data
transfer, and on EKS the NAT gateway's data processing.

## Before you start

You need:

- An AWS account, and credentials for it in your shell. They must be able to
  create VPC, EC2, IAM, RDS and S3 resources (and EKS, or SSM for the EC2
  variant).
- [Terraform](https://developer.hashicorp.com/terraform/install) 1.10 or
  later.
- The [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html)
  v2.
- [kubectl](https://kubernetes.io/docs/tasks/tools/) and
  [Helm](https://helm.sh/docs/intro/install/) 3.
- Your license file and registry login, from the
  [Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app.

The EC2 variant also needs the AWS CLI's
[Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html).

## Steps

1. **Create the AWS resources.** In `examples/eks` or `examples/ec2`, run
   `terraform init` and `terraform apply`. The variant's README has the exact
   commands.
2. **Connect kubectl to the cluster**, as the variant's README shows. It uses
   the `kubeconfig_command` output.
3. **Install Hotdata.** Open the
   [Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app and follow
   "Using our Terraform?". Run its commands in the same directory: they read
   this Terraform's outputs.

## Tear down

On EKS, follow [Tear down](examples/eks/README.md#tear-down) in the EKS
README: it uninstalls Hotdata, deletes its namespace and waits for Hotdata's
disks to be deleted first. Kubernetes created them, not Terraform, so
`terraform destroy` alone would leave them behind, still billed.

On EC2, `terraform destroy` is enough.

`terraform destroy` deletes the database and the bucket's contents.

## Use it as a module

Each example calls a module in `modules/`. To use one from your own
Terraform, call it with a git source and supply the AWS provider. `region`
must match the provider's region; `terraform plan` fails if it does not.

EKS:

```hcl
provider "aws" {
  region = "us-east-1"
}

module "hotdata" {
  source = "github.com/hotdata-dev/terraform-aws-hotdata//modules/eks?ref=v1.0.1"

  region = "us-east-1"
}

output "helm_values" {
  value = module.hotdata.helm_values
}

output "postgres_password" {
  value     = module.hotdata.postgres_password
  sensitive = true
}
```

EC2:

```hcl
provider "aws" {
  region = "us-east-1"
}

module "hotdata" {
  source = "github.com/hotdata-dev/terraform-aws-hotdata//modules/ec2?ref=v1.0.1"

  region = "us-east-1"
}

output "helm_values" {
  value = module.hotdata.helm_values
}

output "postgres_password" {
  value     = module.hotdata.postgres_password
  sensitive = true
}

output "storage_access_key_id" {
  value     = module.hotdata.storage_access_key_id
  sensitive = true
}

output "storage_secret_access_key" {
  value     = module.hotdata.storage_secret_access_key
  sensitive = true
}
```

The module takes the example's variables, except `tags`: set `default_tags`
on your provider instead. It has the example's outputs (see
[Outputs](#outputs)).

The Custom Deployment page's commands run `terraform output` at your root, so
re-export what they read under the same names, as above:

| Variant | Outputs |
|---|---|
| EKS | `helm_values`, `postgres_password` |
| EC2 | `helm_values`, `postgres_password`, `storage_access_key_id`, `storage_secret_access_key` |

The example READMEs' commands also read `kubeconfig_command`. On EKS they
read `kubeconfig_context` and `kubeconfig_cleanup_command`, on EC2
`port_forward_command`. Re-export those too if you follow them.

## Reference

### Instance type

Both variants default to `m8gd.2xlarge`: 8 vCPUs, 32 GiB of memory and a
474 GB local NVMe disk. Hotdata keeps a cache of your data on that disk, so
the instance type must have one (an "instance store"). `terraform plan` stops
if it does not.

The cache is sized to most of that disk: 230 GiB on `m8gd.2xlarge`, leaving
room for Hotdata's other data. Another instance type gets a size from its own
disk. To choose the size yourself, set `cache_budget_gib`.

- `m8gd.xlarge` (4 vCPUs, 16 GiB, 40 GiB cache) costs about $170 a month
  less. It can run short of memory under load. Use it for a quick check only.
- `m8gd.4xlarge` (16 vCPUs, 64 GiB, 610 GiB cache) costs about twice as much. Use it to test
  with more than 2 CPUs and 8 GiB for Hotdata's engine.

### Cost breakdown

On-demand prices in us-east-1, per month, for the resources that bill by the
hour.

| | EKS | EC2 | EC2, no RDS |
|---|---|---|---|
| EKS cluster | $73 | | |
| m8gd.2xlarge instance | $337 | $337 | $337 |
| EBS disks | $12 | $3 | $3 |
| NAT gateway | $33 | | |
| Public IPv4 address | $4 | $4 | $4 |
| RDS db.t4g.medium, 20 GB | $50 | $50 | |
| **Total, plus usage** | **$510** | **$395** | **$345** |

Usage is billed on top, and depends on what you load and query: S3 storage
and requests, data transfer, and on EKS the NAT gateway's data processing.

"EC2, no RDS" runs PostgreSQL inside the cluster instead; see the EC2 README.

### Outputs

Both variants:

| Output | What it is |
|---|---|
| `kubeconfig_command` | Connects kubectl to the cluster |
| `helm_values` | The Helm values file for this install |
| `postgres_password` | The database password (secret) |
| `postgres_host`, `postgres_port`, `postgres_database`, `postgres_user` | The database's address and login |
| `bucket`, `region` | The S3 bucket and its region |

The EKS variant adds `cluster_name`, `irsa_role_arn`, `namespace`,
`release_name`, `kubeconfig_context` and `kubeconfig_cleanup_command`. The EC2 variant adds `instance_id`, `port_forward_command`,
`shell_command`, `storage_access_key_id` and `storage_secret_access_key`
(secret).

The Custom Deployment page's commands read these outputs.

### Versions

Releases are tagged `vMAJOR.MINOR.PATCH`. Each tag's message names the
`hotdata-core` chart version it was tested with. A new MAJOR version needs
action from you: an output or variable was renamed, or `terraform apply` will
replace resources.

### Layout

| Path | Contents |
|---|---|
| `examples/eks/`, `examples/ec2/` | Run Terraform in one of them. Each calls its module and re-exports its outputs. |
| `modules/eks/`, `modules/ec2/` | The two variants, as modules |
| `modules/helm-values/` | Writes the `helm_values` output |
| `tests/` | `tests/values.sh` checks `modules/helm-values` against `tests/fixtures/`; `tests/sg-descriptions.sh` checks the security group descriptions; `tests/outputs.sh` checks that each example re-exports its module's outputs. None creates anything. |
