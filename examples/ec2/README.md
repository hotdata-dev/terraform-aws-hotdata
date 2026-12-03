# Hotdata on a single EC2 instance

Test Hotdata on a single EC2 instance in your own AWS account. It is cheaper
and simpler than the EKS variant.

This creates:

- one `m8gd.2xlarge` instance running k3s, a small Kubernetes distribution;
- a PostgreSQL 17 database on RDS, reachable only from the instance;
- an S3 bucket for Hotdata's data;
- an IAM user with access keys limited to that bucket (outside EKS, Hotdata
  reads S3 credentials from keys, not from the instance's role);
- a VPC for all of it.

The instance accepts no inbound connections. You reach it through AWS Session
Manager, which works over the AWS API.

It costs about $0.54 an hour ($395 a month) in us-east-1 until you tear it
down, plus usage: S3 storage and requests, and data transfer.

## Before you start

You need:

- the tools listed in [Before you start](../../README.md#before-you-start);
- the AWS CLI's
  [Session Manager plugin](https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html);
- your license file and registry login, from the
  [Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app;
- AWS credentials that can create VPC, EC2, IAM, RDS, S3 and SSM resources.

## Steps

Run every command in this directory (`examples/ec2`).

### 1. Create the AWS resources

```bash
terraform init
terraform apply
```

Type `yes` when Terraform asks. To change a setting, such as the region, see
[Variables](#variables).

The instance installs Kubernetes after `terraform apply` finishes. Allow a few
minutes before the next step.

### 2. Connect kubectl to the cluster

The cluster's API is reachable only through Session Manager. In a separate
terminal, in this directory, open a tunnel and leave it running:

```bash
eval "$(terraform output -raw port_forward_command)"
```

Back in your first terminal, download the cluster's kubeconfig and use it:

```bash
eval "$(terraform output -raw kubeconfig_command)"
export KUBECONFIG=$PWD/kubeconfig
kubectl get nodes
```

You should see one node with status `Ready`.

If something goes wrong:

- **"error loading config file"** or an invalid kubeconfig: the instance is
  still installing Kubernetes. Wait a minute and run the `eval` lines again.
- **"connection refused" on `127.0.0.1:6443`**: the tunnel is not up. Start
  it, or start it again, in the other terminal. The tunnel also closes when
  the instance reboots; reopen it afterwards.
- **Port 6443 is taken**, for example by Docker Desktop's Kubernetes: pick
  another local port with `terraform apply -var local_api_port=16443`, then
  run both `eval` commands again. They use the new port.

### 3. Install Hotdata

With kubectl connected, open the
[Custom Deployment page](https://app.hotdata.dev/custom-deployment/) in the Hotdata app and follow "Using our
Terraform?". Run its commands in this directory: they read this Terraform's
outputs.

If something does not start, open a shell on the instance with
`eval "$(terraform output -raw shell_command)"`. Its setup log is
`/var/log/hotdata-test-setup.log`.

## Tear down

Close the Session Manager tunnel (Ctrl-C in its terminal), then:

```bash
terraform destroy
rm kubeconfig
```

Everything Hotdata stored in the cluster lives on the instance, so this
removes it too. It also deletes the database and the bucket's contents.

## Reference

### Variables

Set a variable with `-var name=value` on `terraform apply`, or in a
`terraform.tfvars` file in this directory.

| Variable | Default | What it does |
|---|---|---|
| `region` | `us-east-1` | The AWS region for everything |
| `name` | `hotdata-test` | Prefix for every resource's name |
| `instance_type` | `m8gd.2xlarge` | The instance type. It must have a local NVMe disk; see [Instance type](../../README.md#instance-type) |
| `postgres` | `rds` | `bundled` runs PostgreSQL inside the cluster instead of on RDS. See below |
| `local_api_port` | `6443` | The port on your machine for the tunnel to the cluster's API |
| `k3s_version` | `v1.36.5+k3s1` | The k3s release; Kubernetes 1.35 or later |
| `bucket_force_destroy` | `true` | `false` keeps the bucket when you run `terraform destroy` |
| `cache_budget_gib` | sized from the disk | GiB of data Hotdata caches on the instance's local disk. 230 on `m8gd.2xlarge` |
| `postgres_instance_class` | `db.t4g.medium` | The database's instance class |

### Running PostgreSQL inside the cluster

With `postgres = "bundled"`, Terraform creates no RDS database, and Helm runs
PostgreSQL next to Hotdata. It saves about $50 a month. It does not test
connecting to your own database, which is how you would run in production.
On the Custom Deployment page, skip the database password Secret: the values
file does not use it.

### Reboot rather than stop

The cluster keeps its data on the instance's local NVMe disk. A reboot keeps
that disk; stopping the instance clears it. If the instance was stopped,
replace it:

```bash
terraform apply -replace=module.hotdata.aws_instance.hotdata
```

`terraform apply` never replaces the instance on its own, even when a newer
Ubuntu image comes out or you change `k3s_version`. Use the same command to
move to them. It starts a new, empty cluster. Changing `instance_type` also
replaces the instance, and starts a new, empty cluster.

### Outputs

See [Outputs](../../README.md#outputs). This variant's own:

| Output | What it is |
|---|---|
| `port_forward_command` | Opens the tunnel to the cluster's API |
| `shell_command` | Opens a shell on the instance |
| `instance_id` | The instance's ID |
| `storage_access_key_id`, `storage_secret_access_key` | The bucket's access keys (secret) |
