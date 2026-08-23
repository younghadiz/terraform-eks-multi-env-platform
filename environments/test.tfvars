environment        = "test"
region             = "ca-central-1"
kubernetes_version = "1.35"

vpc_cidr = "10.20.0.0/16"

availability_zones = [
  "ca-central-1a",
  "ca-central-1b",
  "ca-central-1c"
]

private_subnets = [
  "10.20.1.0/24",
  "10.20.2.0/24",
  "10.20.3.0/24"
]

public_subnets = [
  "10.20.101.0/24",
  "10.20.102.0/24",
  "10.20.103.0/24"
]

cluster_endpoint_public_access_cidrs = [
  "162.156.99.247/32", # change this to your laptop internet public IP address (https://whatismyipaddress.com/)
  "198.51.100.20/32"   #needs to change to CICD OR Jenkins/DigitalOcean public IP 
]

node_instance_types = ["t3.medium"]

single_nat_gateway = true

mysql_storage_size = "8Gi"