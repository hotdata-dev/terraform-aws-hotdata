# A test environment for the hotdata-core chart on EKS, in the shape the
# chart recommends for production: Postgres on RDS (postgres.mode=external),
# Redis in the release (redis.mode=bundled), and an S3 bucket the engine
# reaches through IRSA (storage.mode=external, storage.external.useIrsa=true),
# with the inertia read cache on.
#
# Test-only choices, each marked where it is made: the bucket and the RDS
# instance are deleted with everything in them on `terraform destroy`, RDS
# keeps no backups, and the cluster's API endpoint is public (limited by
# var.cluster_endpoint_public_access_cidrs).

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

data "aws_ec2_instance_type" "node" {
  instance_type = var.node_instance_type

  # The read cache must live on instance-store NVMe, and nodeadm's RAID-0
  # below fails closed on a type without one: the node would never join.
  lifecycle {
    postcondition {
      condition     = self.instance_storage_supported
      error_message = "node_instance_type ${var.node_instance_type} has no instance-store NVMe. Use a type with local NVMe, such as m8gd.2xlarge."
    }
  }
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)

  # Graviton instance types get the arm64 node image; the chart's images are
  # published for both architectures.
  arm64 = contains(data.aws_ec2_instance_type.node.supported_architectures, "arm64")

  # The ServiceAccount the chart creates: the release's full name, which is
  # the release name itself when it contains "hotdata-core".
  service_account = strcontains(var.release_name, "hotdata-core") ? var.release_name : "${var.release_name}-hotdata-core"

  # Bucket names are global: the account id keeps two accounts' test buckets
  # from colliding.
  bucket_name = coalesce(var.bucket_name, "${var.name}-${data.aws_caller_identity.current.account_id}-${var.region}")
}

# --- network ----------------------------------------------------------------

# Two AZs (EKS and RDS both need subnets in two). Nodes run in the private
# subnets behind one NAT gateway; RDS gets its own database subnets.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "6.9.0"

  name = var.name
  cidr = var.vpc_cidr
  azs  = local.azs

  public_subnets   = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i)]
  private_subnets  = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 4, i + 1)]
  database_subnets = [for i, _ in local.azs : cidrsubnet(var.vpc_cidr, 8, i + 100)]

  # One NAT gateway, not one per AZ: cheaper, and enough for a test.
  enable_nat_gateway           = true
  single_nat_gateway           = true
  create_database_subnet_group = true

  public_subnet_tags  = { "kubernetes.io/role/elb" = "1" }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = "1" }
}

# S3 traffic from the nodes goes through this endpoint instead of the NAT
# gateway: free, and the engine and the read cache move most of their bytes
# to and from the bucket.
resource "aws_vpc_endpoint" "s3" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.region}.s3"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
  tags              = { Name = "${var.name}-s3" }
}

# --- cluster ----------------------------------------------------------------

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.30.2"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  # kubectl and helm run from your machine. Narrow the CIDRs to your own.
  endpoint_public_access       = true
  endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs

  # Whoever runs `terraform apply` gets cluster-admin.
  enable_cluster_creator_admin_permissions = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  addons = {
    vpc-cni = {
      before_compute = true
    }
    kube-proxy = {}
    coredns    = {}
    # Volumes for the engine and the bundled Redis. The chart's install
    # refuses without a default StorageClass, and a new EKS cluster has none,
    # so the driver creates one (gp3).
    aws-ebs-csi-driver = {
      service_account_role_arn = aws_iam_role.ebs_csi.arn
      configuration_values = jsonencode({
        defaultStorageClass = { enabled = true }
      })
    }
  }

  eks_managed_node_groups = {
    default = {
      ami_type       = local.arm64 ? "AL2023_ARM_64_STANDARD" : "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]
      min_size       = var.node_count
      max_size       = var.node_count
      desired_size   = var.node_count

      # nodeadm stripes the instance-store NVMe (RAID-0) and moves the
      # kubelet's and containerd's data onto it, before either starts, on every
      # boot. Pod ephemeral storage, where the read cache's emptyDir lands, is
      # then on NVMe. EKS merges this NodeConfig with the one it generates.
      cloudinit_pre_nodeadm = [{
        content_type = "application/node.eks.aws"
        content      = <<-EOT
          ---
          apiVersion: node.eks.aws/v1alpha1
          kind: NodeConfig
          spec:
            instance:
              localStorage:
                strategy: RAID0
        EOT
      }]

      # With the data on NVMe, the root volume holds only the OS.
      block_device_mappings = {
        root = {
          device_name = "/dev/xvda"
          ebs = {
            volume_size           = var.node_root_volume_gb
            volume_type           = "gp3"
            encrypted             = true
            delete_on_termination = true
          }
        }
      }
    }
  }
}

# The EBS CSI driver's controller, through IRSA.
resource "aws_iam_role" "ebs_csi" {
  name = "${var.name}-ebs-csi"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = module.eks.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${module.eks.oidc_provider}:sub" = "system:serviceaccount:kube-system:ebs-csi-controller-sa"
          "${module.eks.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

# --- bucket -----------------------------------------------------------------

resource "aws_s3_bucket" "data" {
  bucket = local.bucket_name
  # TEST ONLY: `terraform destroy` deletes the bucket and every object in it.
  # Set var.bucket_force_destroy = false for data you want to keep.
  force_destroy = var.bucket_force_destroy
}

# New buckets block public access and encrypt with SSE-S3 by default; these
# say so explicitly.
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

# --- engine role (IRSA) -----------------------------------------------------

# Assumable only by the chart's ServiceAccount in var.namespace. Every
# container in the engine pod (the engine and the inertia read cache) uses it.
resource "aws_iam_role" "engine" {
  name = "${var.name}-engine"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = module.eks.oidc_provider_arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${module.eks.oidc_provider}:sub" = "system:serviceaccount:${var.namespace}:${local.service_account}"
          "${module.eks.oidc_provider}:aud" = "sts.amazonaws.com"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "engine_bucket" {
  name = "bucket"
  role = aws_iam_role.engine.id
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

# --- Postgres (RDS) ---------------------------------------------------------

# The master password is in Terraform state. Keep the state somewhere
# private, or move it to a remote backend before you apply.
resource "random_password" "postgres" {
  length  = 32
  special = false
}

resource "aws_security_group" "postgres" {
  name        = "${var.name}-postgres"
  description = "Postgres from the cluster nodes"
  vpc_id      = module.vpc.vpc_id
  tags        = { Name = "${var.name}-postgres" }
}

# Pods use their node's security groups (the VPC CNI's default).
resource "aws_vpc_security_group_ingress_rule" "postgres_from_nodes" {
  security_group_id            = aws_security_group.postgres.id
  description                  = "Postgres from the EKS nodes"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = module.eks.node_security_group_id
}

resource "aws_db_instance" "postgres" {
  identifier             = var.name
  engine                 = "postgres"
  engine_version         = var.postgres_engine_version
  instance_class         = var.postgres_instance_class
  allocated_storage      = var.postgres_storage_gb
  storage_type           = "gp3"
  storage_encrypted      = true
  db_name                = var.postgres_database
  username               = var.postgres_user
  password               = random_password.postgres.result
  db_subnet_group_name   = module.vpc.database_subnet_group_name
  vpc_security_group_ids = [aws_security_group.postgres.id]
  publicly_accessible    = false
  multi_az               = false

  # TEST ONLY: no backups and no final snapshot, so `terraform destroy`
  # deletes the database and its data outright.
  backup_retention_period  = 0
  skip_final_snapshot      = true
  delete_automated_backups = true
  deletion_protection      = false
  apply_immediately        = true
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
  nvme_gib = data.aws_ec2_instance_type.node.total_instance_storage * 1e9 / pow(2, 30)
  cache_budget_gib = coalesce(
    var.cache_budget_gib,
    max(10, floor((local.nvme_gib * 0.9 - 150) / 1.05 / 10) * 10),
  )
}
