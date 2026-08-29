module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.24.0"

  name               = local.cluster_name
  kubernetes_version = var.kubernetes_version

  iam_role_name            = "${var.environment}-eks-cluster-role"
  iam_role_use_name_prefix = false

  endpoint_public_access  = true
  endpoint_private_access = true

  endpoint_public_access_cidrs = (
    var.cluster_endpoint_public_access_cidrs
  )

  enable_cluster_creator_admin_permissions = true

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.private_subnets

  addons = {
    coredns = {
      addon_version = "v1.14.3-eksbuild.14"
    }

    kube-proxy = {
      addon_version = "v1.35.3-eksbuild.21"
    }

    vpc-cni = {
      addon_version  = "v1.23.0-eksbuild.1"
      before_compute = true
    }

    eks-pod-identity-agent = {
      addon_version  = "v1.4.0-eksbuild.1"
      before_compute = true
    }

    aws-ebs-csi-driver = {
      addon_version = "v1.64.0-eksbuild.1"

      pod_identity_association = [{
        role_arn = (
          module.aws_ebs_csi_pod_identity.iam_role_arn
        )

        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  eks_managed_node_groups = {
    general = {
      name            = "${var.environment}-general"
      use_name_prefix = false

      ami_type = "AL2023_x86_64_STANDARD"

      instance_types = var.node_instance_types

      disk_size = var.node_disk_size

      min_size     = 3
      max_size     = 3
      desired_size = 3

      iam_role_name            = "${var.environment}-eks-node-role"
      iam_role_use_name_prefix = false

      labels = {
        workload = "stateful-and-platform"
      }
    }
  }

  fargate_profiles = {
    java_app = {
      name = "${var.environment}-java-app"

      subnet_ids = module.vpc.private_subnets

      selectors = [{
        namespace = "my-app"
      }]

      iam_role_name            = "${var.environment}-fargate-role"
      iam_role_use_name_prefix = false
    }
  }

  tags = local.common_tags
}