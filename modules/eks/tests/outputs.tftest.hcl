# The commands the README runs from outputs. Mock providers and module
# outputs: nothing is created, and the EKS and VPC modules are not planned.

mock_provider "aws" {
  mock_data "aws_region" {
    defaults = { region = "us-east-1" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "111122223333" }
  }
  mock_data "aws_availability_zones" {
    defaults = { names = ["us-east-1a", "us-east-1b", "us-east-1c"] }
  }
  mock_data "aws_ec2_instance_type" {
    defaults = {
      instance_storage_supported = true
      total_instance_storage     = 474
      supported_architectures    = ["arm64"]
    }
  }
}

mock_provider "random" {}

override_module {
  target = module.eks
  outputs = {
    cluster_name           = "hotdata-test"
    cluster_arn            = "arn:aws:eks:us-east-1:111122223333:cluster/hotdata-test"
    oidc_provider          = "oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE"
    oidc_provider_arn      = "arn:aws:iam::111122223333:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/EXAMPLE"
    node_security_group_id = "sg-00000000000000001"
  }
}

override_module {
  target = module.vpc
  outputs = {
    vpc_id                     = "vpc-00000000000000001"
    private_subnets            = ["subnet-00000000000000001", "subnet-00000000000000002"]
    private_route_table_ids    = ["rtb-00000000000000001"]
    database_subnet_group_name = "hotdata-test"
  }
}

# Tear down removes this cluster's entries from the kubeconfig by name, never
# whatever context happens to be current. aws eks update-kubeconfig names the
# context, the cluster and the user after the cluster's ARN.
run "kubeconfig_cleanup_command" {
  command = apply

  assert {
    condition = output.kubeconfig_cleanup_command == join(" && ", [
      "kubectl config delete-context arn:aws:eks:us-east-1:111122223333:cluster/hotdata-test",
      "kubectl config delete-cluster arn:aws:eks:us-east-1:111122223333:cluster/hotdata-test",
      "kubectl config delete-user arn:aws:eks:us-east-1:111122223333:cluster/hotdata-test",
    ])
    error_message = "kubeconfig_cleanup_command must delete exactly this cluster's context, cluster and user"
  }
}

# The tear-down's helm and kubectl commands name this context explicitly, so
# they act on this cluster even if another one is current.
run "kubeconfig_context" {
  command = apply

  assert {
    condition     = output.kubeconfig_context == "arn:aws:eks:us-east-1:111122223333:cluster/hotdata-test"
    error_message = "kubeconfig_context must be the context aws eks update-kubeconfig creates: the cluster's ARN"
  }
}

# var.region builds the S3 endpoint's service name and the commands, so it
# must be the provider's region. A mismatch fails at plan, before anything
# is created in the provider's region.
run "region_differs_from_provider" {
  command = plan

  variables {
    region = "us-west-2"
  }

  expect_failures = [data.aws_region.current]
}
