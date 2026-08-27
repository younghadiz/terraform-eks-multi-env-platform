module "aws_ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.8.2"

  name            = "${var.environment}-ebs-csi-role"
  use_name_prefix = false

  attach_aws_ebs_csi_policy = true

  aws_ebs_csi_policy_name = "${var.environment}-ebs-csi-policy"

  tags = local.common_tags
}