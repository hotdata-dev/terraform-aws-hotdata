# The instance holds the cluster and every volume on its local NVMe, so a
# routine apply must never replace it, or stop and start it (which clears the
# NVMe). Runs against mock providers: nothing is created.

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
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
}

mock_provider "random" {}

override_data {
  target = data.aws_ssm_parameter.ubuntu
  values = { value = "ami-00000000000000001" }
}

run "create" {
  command = apply
}

# Canonical publishes a newer Ubuntu image, and the boot script changes.
run "newer_image_and_user_data" {
  command = apply

  variables {
    k3s_version = "v1.36.6+k3s1"
  }

  override_data {
    target = data.aws_ssm_parameter.ubuntu
    values = { value = "ami-00000000000000002" }
  }

  # A replaced instance would carry the new image; the kept one, the first.
  assert {
    condition     = nonsensitive(aws_instance.hotdata.ami) == "ami-00000000000000001"
    error_message = "a routine apply replaced the instance (new AMI), which erases the cluster on its NVMe"
  }
}

# A new instance type must replace the instance, not resize it in place: the
# provider resizes with a stop/start, which clears the NVMe, and the kept
# (ignored) AMI may be for the other architecture. A replacement takes the
# current image.
run "new_instance_type" {
  command = apply

  variables {
    instance_type = "m8gd.4xlarge"
  }

  override_data {
    target = data.aws_ssm_parameter.ubuntu
    values = { value = "ami-00000000000000002" }
  }

  assert {
    condition     = nonsensitive(aws_instance.hotdata.ami) == "ami-00000000000000002"
    error_message = "a new instance_type did not replace the instance"
  }
}

# The tunnel's local port is a setting (6443 clashes with a local Kubernetes),
# and the kubeconfig must point at the same port.
run "local_api_port" {
  command = apply

  variables {
    local_api_port = 16443
  }

  assert {
    condition     = strcontains(output.port_forward_command, "\"localPortNumber\":[\"16443\"]") && strcontains(output.port_forward_command, "\"portNumber\":[\"6443\"]")
    error_message = "port_forward_command must forward local port 16443 to the instance's 6443"
  }

  assert {
    condition     = strcontains(output.kubeconfig_command, "https://127.0.0.1:16443")
    error_message = "kubeconfig_command must point the kubeconfig at local port 16443"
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
