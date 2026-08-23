module "aws_ebs_csi_pod_identity" {
  source  = "terraform-aws-modules/eks-pod-identity/aws"
  version = "2.8.2"

  name = "${local.cluster_name}-ebs-csi"

  attach_aws_ebs_csi_policy = true

  tags = local.common_tags
}