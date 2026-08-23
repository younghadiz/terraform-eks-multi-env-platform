resource "helm_release" "mysql" {
  name      = "mysql"
  namespace = "mysql"

  repository = "https://charts.bitnami.com/bitnami"
  chart      = "mysql"
  version    = var.mysql_chart_version

  timeout = 900
  wait    = true
  atomic  = true

  values = [
    file("${path.module}/helm/mysql-values.yaml")
  ]

  set = [
    {
      name  = "auth.database"
      value = var.mysql_database
    },
    {
      name  = "auth.username"
      value = var.mysql_username
    },
    {
      name  = "primary.persistence.size"
      value = var.mysql_storage_size
    },
    {
      name  = "secondary.persistence.size"
      value = var.mysql_storage_size
    }
  ]

  set_sensitive = [
    {
      name  = "auth.rootPassword"
      value = var.mysql_root_password
    },
    {
      name  = "auth.password"
      value = var.mysql_password
    }
  ]

  depends_on = [
    module.eks,
    module.aws_ebs_csi_pod_identity,
    kubernetes_namespace_v1.mysql,
    kubernetes_storage_class_v1.gp3
  ]
}