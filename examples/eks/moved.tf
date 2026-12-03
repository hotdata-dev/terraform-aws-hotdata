# Addresses from before the resources moved into ../../modules/eks, so an
# existing state moves instead of being replaced.

moved {
  from = aws_vpc_endpoint.s3
  to   = module.hotdata.aws_vpc_endpoint.s3
}

moved {
  from = aws_iam_role.ebs_csi
  to   = module.hotdata.aws_iam_role.ebs_csi
}

moved {
  from = aws_iam_role_policy_attachment.ebs_csi
  to   = module.hotdata.aws_iam_role_policy_attachment.ebs_csi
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
  from = aws_iam_role.engine
  to   = module.hotdata.aws_iam_role.engine
}

moved {
  from = aws_iam_role_policy.engine_bucket
  to   = module.hotdata.aws_iam_role_policy.engine_bucket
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
  from = aws_vpc_security_group_ingress_rule.postgres_from_nodes
  to   = module.hotdata.aws_vpc_security_group_ingress_rule.postgres_from_nodes
}

moved {
  from = aws_db_instance.postgres
  to   = module.hotdata.aws_db_instance.postgres
}

moved {
  from = module.vpc
  to   = module.hotdata.module.vpc
}

moved {
  from = module.eks
  to   = module.hotdata.module.eks
}

moved {
  from = module.helm_values
  to   = module.hotdata.module.helm_values
}
