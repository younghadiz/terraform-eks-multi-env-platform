output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS API endpoint."
  value       = module.eks.cluster_endpoint
}

output "region" {
  description = "AWS region."
  value       = var.region
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.vpc.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.vpc.private_subnets
}

output "managed_node_group_names" {
  description = "Managed node group autoscaling groups."

  value = (
    module.eks.eks_managed_node_groups_autoscaling_group_names
  )
}

output "fargate_profiles" {
  description = "Fargate profile details."
  value       = module.eks.fargate_profiles
}

output "mysql_release_name" {
  description = "MySQL Helm release."
  value       = helm_release.mysql.name
}

output "kubeconfig_command" {
  description = "Command used to configure kubectl."

  value = (
    "aws eks update-kubeconfig --name ${module.eks.cluster_name} --region ${var.region}"
  )
}