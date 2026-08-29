environment        = "staging"
region             = "ca-central-1"
kubernetes_version = "1.35"

vpc_cidr = "10.30.0.0/16"

availability_zones = [
  "ca-central-1a",
  "ca-central-1b",
  "ca-central-1d"
]

private_subnets = [
  "10.30.1.0/24",
  "10.30.2.0/24",
  "10.30.3.0/24"
]

public_subnets = [
  "10.30.101.0/24",
  "10.30.102.0/24",
  "10.30.103.0/24"
]

cluster_endpoint_public_access_cidrs = [
  "162.156.99.247/32", # change this to your laptop internet public IP address (https://whatismyipaddress.com/)
  "159.89.124.116/32"  #needs to change to CICD OR Jenkins/DigitalOcean public IP
]

node_instance_types = ["t3.medium"]

single_nat_gateway = true

mysql_storage_size = "8Gi"