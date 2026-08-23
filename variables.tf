variable "project_name" {
  description = "Base name used for AWS and Kubernetes resources."
  type        = string
  default     = "terraform-eks-multi-env-platform"
}

variable "environment" {
  description = "Deployment environment: dev, test, or staging."
  type        = string

  validation {
    condition = contains(
      ["dev", "test", "staging"],
      var.environment
    )

    error_message = "environment must be one of: dev, test, staging."
  }
}

variable "region" {
  description = "AWS region for the VPC and EKS cluster."
  type        = string
  default     = "ca-central-1"
}

variable "kubernetes_version" {
  description = "Amazon EKS Kubernetes minor version."
  type        = string
  default     = "1.35"
}

variable "vpc_cidr" {
  description = "CIDR block for the environment VPC."
  type        = string
}

variable "availability_zones" {
  description = "Three Availability Zones."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) == 3
    error_message = "Exactly three availability zones must be supplied."
  }
}

variable "private_subnets" {
  description = "Three private subnet CIDRs."
  type        = list(string)

  validation {
    condition     = length(var.private_subnets) == 3
    error_message = "Exactly three private subnet CIDRs must be supplied."
  }
}

variable "public_subnets" {
  description = "Three public subnet CIDRs."
  type        = list(string)

  validation {
    condition     = length(var.public_subnets) == 3
    error_message = "Exactly three public subnet CIDRs must be supplied."
  }
}

variable "single_nat_gateway" {
  description = "Use a single NAT Gateway to reduce lab costs."
  type        = bool
  default     = true
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "Networks allowed to access the EKS API."
  type        = list(string)
}

variable "node_instance_types" {
  description = "EC2 instance types for the EKS managed nodes."
  type        = list(string)
  default     = ["t3.medium"]
}

variable "node_disk_size" {
  description = "Root disk size for worker nodes."
  type        = number
  default     = 30
}

variable "mysql_chart_version" {
  description = "Optional MySQL Helm chart version."
  type        = string
  default     = null
}

variable "mysql_database" {
  description = "Application database."
  type        = string
  default     = "myappdb"
}

variable "mysql_username" {
  description = "Application database user."
  type        = string
  default     = "myappuser"
}

variable "mysql_root_password" {
  description = "MySQL root password."
  type        = string
  sensitive   = true
}

variable "mysql_password" {
  description = "Application MySQL password."
  type        = string
  sensitive   = true
}

variable "mysql_storage_size" {
  description = "Storage requested by each MySQL instance."
  type        = string
  default     = "8Gi"
}