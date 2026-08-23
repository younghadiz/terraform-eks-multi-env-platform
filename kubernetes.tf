resource "kubernetes_namespace_v1" "java_app" {
  metadata {
    name = "my-app"

    labels = {
      environment = var.environment
      workload    = "java-application"
    }
  }

  depends_on = [module.eks]
}

resource "kubernetes_namespace_v1" "mysql" {
  metadata {
    name = "mysql"

    labels = {
      environment = var.environment
      workload    = "database"
    }
  }

  depends_on = [module.eks]
}

resource "kubernetes_storage_class_v1" "gp3" {
  metadata {
    name = "gp3"
  }

  storage_provisioner = "ebs.csi.aws.com"

  reclaim_policy = "Delete"

  volume_binding_mode = "WaitForFirstConsumer"

  allow_volume_expansion = true

  parameters = {
    type      = "gp3"
    encrypted = "true"
    fsType    = "ext4"
  }

  depends_on = [module.eks]
}