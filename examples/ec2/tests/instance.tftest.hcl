# The instance holds the cluster and every volume on its local NVMe, so a
# routine apply must never replace it, or stop and start it (which clears the
# NVMe). Runs against mock providers: nothing is created.

mock_provider "aws" {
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
