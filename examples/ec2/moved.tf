# Addresses from before the resources moved into ../../modules/ec2, so an
# existing state moves instead of being replaced.

moved {
  from = aws_vpc_endpoint.s3
  to   = module.hotdata.aws_vpc_endpoint.s3
}

moved {
  from = aws_security_group.box
  to   = module.hotdata.aws_security_group.box
}

moved {
  from = aws_s3_bucket.data
  to   = module.hotdata.aws_s3_bucket.data
}

moved {
  from = aws_s3_bucket_public_access_block.data
  to   = module.hotdata.aws_s3_bucket_public_access_block.data
}

moved {
  from = aws_s3_bucket_server_side_encryption_configuration.data
  to   = module.hotdata.aws_s3_bucket_server_side_encryption_configuration.data
}

moved {
  from = aws_iam_user.storage
  to   = module.hotdata.aws_iam_user.storage
}

moved {
  from = aws_iam_user_policy.storage
  to   = module.hotdata.aws_iam_user_policy.storage
}

moved {
  from = aws_iam_access_key.storage
  to   = module.hotdata.aws_iam_access_key.storage
}

moved {
  from = random_password.postgres
  to   = module.hotdata.random_password.postgres
}

moved {
  from = aws_security_group.postgres
  to   = module.hotdata.aws_security_group.postgres
}

moved {
  from = aws_vpc_security_group_ingress_rule.postgres_from_box
  to   = module.hotdata.aws_vpc_security_group_ingress_rule.postgres_from_box
}

moved {
  from = aws_db_instance.postgres
  to   = module.hotdata.aws_db_instance.postgres
}

moved {
  from = aws_iam_role.box
  to   = module.hotdata.aws_iam_role.box
}

moved {
  from = aws_iam_role_policy_attachment.ssm
  to   = module.hotdata.aws_iam_role_policy_attachment.ssm
}

moved {
  from = aws_iam_role_policy.kubeconfig
  to   = module.hotdata.aws_iam_role_policy.kubeconfig
}

moved {
  from = aws_iam_instance_profile.box
  to   = module.hotdata.aws_iam_instance_profile.box
}

moved {
  from = aws_ssm_parameter.kubeconfig
  to   = module.hotdata.aws_ssm_parameter.kubeconfig
}

moved {
  from = terraform_data.instance_type
  to   = module.hotdata.terraform_data.instance_type
}

moved {
  from = aws_instance.hotdata
  to   = module.hotdata.aws_instance.hotdata
}

moved {
  from = module.vpc
  to   = module.hotdata.module.vpc
}

moved {
  from = module.helm_values
  to   = module.hotdata.module.helm_values
}
