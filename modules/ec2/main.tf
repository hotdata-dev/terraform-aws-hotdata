# A test environment for the hotdata-core chart on one EC2 instance running
# single-node k3s: Postgres on RDS (postgres.mode=external; or in the release,
# see var.postgres), Redis in the release (redis.mode=bundled), and an S3
# bucket the engine reaches with an IAM user's access keys
# (storage.mode=external), with the inertia read cache on.
#
# Why access keys and not the instance role: the engine reads S3 credentials
# from static keys or from EKS IRSA only. It does not use an instance role, so
# off EKS the chart needs keys. The keys can reach this bucket and nothing
# else, and they are in Terraform state.
#
# The instance has no inbound rules. You reach it, and the Kubernetes API,
# through SSM Session Manager.
#
# Test-only choices, each marked where it is made: the bucket and the RDS
# instance are deleted with everything in them on `terraform destroy`, and RDS
# keeps no backups.

data "aws_caller_identity" "current" {}

# var.region names the S3 endpoint's service and goes into the commands and
# the values, while the provider decides where resources are created. Stop
# at plan if they differ. Nothing reads it: the postcondition is its job.
# tflint-ignore: terraform_unused_declarations
data "aws_region" "current" {
  lifecycle {
    postcondition {
      condition     = self.region == var.region
      error_message = "region is ${var.region} but the aws provider's region is ${self.region}. Set them the same."
    }
  }
}

data "aws_availability_zones" "available" {
  state = "available"
  filter {
    name   = "opt-in-status"
    values = ["opt-in-not-required"]
  }
}

data "aws_ec2_instance_type" "this" {
  instance_type = var.instance_type

  # The read cache must live on instance-store NVMe, and the instance refuses
  # to start k3s without one.
  lifecycle {
    postcondition {
      condition     = self.instance_storage_supported
      error_message = "instance_type ${var.instance_type} has no instance-store NVMe. Use a type with local NVMe, such as m8gd.2xlarge."
    }
  }
}

# Ubuntu 24.04, arm64 for Graviton instance types. The chart's images are
# published for both architectures.
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/${local.arm64 ? "arm64" : "amd64"}/hvm/ebs-gp3/ami-id"
}

locals {
  azs   = slice(data.aws_availability_zones.available.names, 0, 2)
  arm64 = contains(data.aws_ec2_instance_type.this.supported_architectures, "arm64")
  rds   = var.postgres == "rds"

  bucket_name          = coalesce(var.bucket_name, "${var.name}-${data.aws_caller_identity.current.account_id}-${var.region}")
  kubeconfig_parameter = "/${var.name}/kubeconfig"
}

# --- network ----------------------------------------------------------------

# Public subnets for the instance (outbound through an internet gateway, no
# NAT gateway to pay for) and database subnets for RDS, in two AZs because RDS
# needs two.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = var.name
  cidr = var.vpc_cidr
  azs  = local.azs

  public_subnets               = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  database_subnets             = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 100)]
  create_database_subnet_group = true
  enable_nat_gateway           = false
}

# The engine and the read cache reach the bucket through this endpoint: free,
# and it keeps their traffic inside the VPC.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.public_route_table_ids
  tags              = { Name = "${var.name}-s3" }
}

# Outbound only. Session Manager needs no inbound rule.
resource "aws_security_group" "box" {
  name        = "${var.name}-box"
  description = "hotdata test instance: egress only"
  vpc_id      = module.vpc.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name}-box" }
}

# --- bucket and its keys ----------------------------------------------------

resource "aws_s3_bucket" "data" {
  bucket = local.bucket_name
  # TEST ONLY: `terraform destroy` deletes the bucket and every object in it.
  # Set var.bucket_force_destroy = false for data you want to keep.
  force_destroy = var.bucket_force_destroy
}

resource "aws_s3_bucket_public_access_block" "data" {
  bucket                  = aws_s3_bucket.data.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data" {
  bucket = aws_s3_bucket.data.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_iam_user" "storage" {
  name = "${var.name}-storage"
}

resource "aws_iam_user_policy" "storage" {
  name = "bucket"
  user = aws_iam_user.storage.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket", "s3:GetBucketLocation", "s3:ListBucketMultipartUploads"]
        Resource = aws_s3_bucket.data.arn
      },
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject", "s3:PutObject", "s3:DeleteObject",
          "s3:AbortMultipartUpload", "s3:ListMultipartUploadParts",
        ]
        Resource = "${aws_s3_bucket.data.arn}/*"
      },
    ]
  })
}

# The secret key is in Terraform state. Keep the state somewhere private.
resource "aws_iam_access_key" "storage" {
  user = aws_iam_user.storage.name
}

# --- Postgres (RDS) ---------------------------------------------------------

resource "random_password" "postgres" {
  count   = local.rds ? 1 : 0
  length  = 32
  special = false
}

resource "aws_security_group" "postgres" {
  count       = local.rds ? 1 : 0
  name        = "${var.name}-postgres"
  description = "Postgres from the test instance"
  vpc_id      = module.vpc.vpc_id
  tags        = { Name = "${var.name}-postgres" }
}

# Pod traffic leaving k3s is masqueraded as the instance's address, so the
# instance's security group covers the engine pod.
resource "aws_vpc_security_group_ingress_rule" "postgres_from_box" {
  count                        = local.rds ? 1 : 0
  security_group_id            = aws_security_group.postgres[0].id
  description                  = "Postgres from the test instance"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.box.id
}

resource "aws_db_instance" "postgres" {
  count                  = local.rds ? 1 : 0
  identifier             = var.name
  engine                 = "postgres"
  engine_version         = var.postgres_engine_version
  instance_class         = var.postgres_instance_class
  allocated_storage      = var.postgres_storage_gb
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = var.postgres_database
  username               = var.postgres_user
  password               = random_password.postgres[0].result
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.postgres[0].id]
  # Same AZ as the instance, the closest RDS gets.
  availability_zone   = local.azs[0]
  publicly_accessible = false
  multi_az            = false

  # TEST ONLY: no backups and no final snapshot, so `terraform destroy`
  # deletes the database and its data outright.
  backup_retention_period  = 0
  skip_final_snapshot      = true
  delete_automated_backups = true
  deletion_protection      = false
  apply_immediately        = true
}

# --- instance role ----------------------------------------------------------

# Session Manager, and writing the kubeconfig parameter. Nothing else: the
# engine's bucket access is the IAM user's keys, and pods cannot reach this
# role (see metadata_options below).
resource "aws_iam_role" "box" {
  name = "${var.name}-box"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm" {
  role       = aws_iam_role.box.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "kubeconfig" {
  name = "kubeconfig"
  role = aws_iam_role.box.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:PutParameter"]
      Resource = aws_ssm_parameter.kubeconfig.arn
    }]
  })
}

resource "aws_iam_instance_profile" "box" {
  name = "${var.name}-box"
  role = aws_iam_role.box.name
}

# The instance overwrites the placeholder with k3s's kubeconfig once the
# cluster is up. Terraform owns the parameter so that destroy removes it.
resource "aws_ssm_parameter" "kubeconfig" {
  name  = local.kubeconfig_parameter
  type  = "SecureString"
  tier  = "Advanced" # a kubeconfig with embedded certificates can pass 4 KB
  value = "pending: the instance writes the kubeconfig here once k3s is up"

  lifecycle {
    ignore_changes = [value]
  }
}

# --- the instance -----------------------------------------------------------

# Holds the instance type, so a change to it replaces the instance (see its
# lifecycle block).
resource "terraform_data" "instance_type" {
  input = var.instance_type
}

resource "aws_instance" "hotdata" {
  ami                         = data.aws_ssm_parameter.ubuntu.value
  instance_type               = var.instance_type
  subnet_id                   = module.vpc.public_subnets[0]
  associate_public_ip_address = true # outbound only; no inbound rule exists
  vpc_security_group_ids      = [aws_security_group.box.id]
  iam_instance_profile        = aws_iam_instance_profile.box.name

  # The OS only: k3s, pod ephemeral storage (the read cache) and the chart's
  # volumes are on the instance-store NVMe (host/local-disk.sh).
  root_block_device {
    volume_type           = "gp3"
    volume_size           = var.root_volume_gb
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_tokens = "required"
    # One hop: the host reaches the instance metadata service, containers do
    # not, so no pod can take the instance role.
    http_put_response_hop_limit = 1
  }

  user_data_base64 = base64gzip(templatefile("${path.module}/host/cloud-init.yaml.tftpl", {
    env = {
      REGION               = var.region
      K3S_VERSION          = var.k3s_version
      KUBECONFIG_PARAMETER = local.kubeconfig_parameter
    }
    files = {
      "setup.sh"      = file("${path.module}/host/setup.sh")
      "local-disk.sh" = file("${path.module}/host/local-disk.sh")
    }
  }))

  # The instance writes the parameter within minutes of boot.
  depends_on = [aws_iam_role_policy.kubeconfig, aws_iam_role_policy_attachment.ssm]

  # The cluster and its volumes live on the instance's NVMe, so an apply must
  # never replace the instance (a new Ubuntu image under the stable/current
  # parameter would) or stop and start it (a changed user_data would), which
  # clears the NVMe. Take a new image or k3s version on purpose, by replacing
  # this resource (in examples/ec2,
  # `terraform apply -replace=module.hotdata.aws_instance.hotdata`). A new
  # instance type replaces the instance rather than resizing it, which would
  # stop and start it, and keep an image that may be for the other
  # architecture.
  lifecycle {
    ignore_changes       = [ami, user_data_base64]
    replace_triggered_by = [terraform_data.instance_type]
  }

  tags = { Name = var.name }
}

# The read cache's default size, from the node's local NVMe. The node is
# Hotdata's alone, so the cache takes most of the disk. It must still fit:
#
#   - the kubelet evicts pods when less than 10% of the disk is free (its
#     default nodefs.available on EKS AL2023 and k3s), so plan within 90%;
#   - 150 GiB stays for the rest: images and logs (about 10), Hotdata's
#     volume (100), Redis (5), Postgres when it runs in the cluster (20) and
#     about 15 spare. On the EC2 example those volumes sit on the same NVMe;
#     on EKS they are EBS, and the room is spare;
#   - the cache's volume is the budget plus about 5% (the chart's rule).
#
# budget = floor((0.9 x NVMe GiB - 150) / 1.05), down to a multiple of 10.
# m8gd.2xlarge (474 GB = 441 GiB): (397 - 150) / 1.05 = 235, so 230 GiB, a
# 242 GiB volume. m8gd.xlarge gives 40, m8gd.4xlarge 610.
locals {
  nvme_gib = data.aws_ec2_instance_type.this.total_instance_storage * 1e9 / pow(2, 30)
  cache_budget_gib = coalesce(
    var.cache_budget_gib,
    max(10, floor((local.nvme_gib * 0.9 - 150) / 1.05 / 10) * 10),
  )
}
