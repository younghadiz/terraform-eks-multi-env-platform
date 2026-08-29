# Terraform EKS Multi-Environment Platform

Production-style Infrastructure as Code for provisioning a reusable **multi-environment Amazon EKS platform** with Terraform, Jenkins CI/CD, EKS Fargate, persistent MySQL storage, EBS CSI, and isolated S3 remote state.

The project supports:

* `dev`
* `test`
* `staging`

using a single Terraform codebase with environment-specific variables and backend configuration.

---

## Architecture

```text
Developer
   |
   v
GitHub / GitLab
   |
   v
Jenkins Multibranch Pipeline
   |
   v
Terraform
   |
   v
Encrypted S3 Remote State
   |
   v
AWS
   |
   v
VPC
├── 3 Public Subnets
├── 3 Private Subnets
└── NAT Gateway
        |
        v
     Amazon EKS
     ├── EC2 Managed Node Group
     │   ├── Worker Node 1
     │   ├── Worker Node 2
     │   └── Worker Node 3
     │
     └── EKS Fargate
         └── my-app namespace

EC2 Managed Nodes
   |
   v
MySQL
   |
   v
PersistentVolumeClaims
   |
   v
gp3 StorageClass
   |
   v
EBS CSI Driver
   |
   v
Encrypted Amazon EBS
```

> Architecture diagram: `docs/architecture/terraform-eks-platform-architecture.png`

---

## Core Capabilities

* Reusable Terraform configuration across multiple environments
* Isolated S3 remote state for `dev`, `test`, and `staging`
* Native Terraform S3 state locking
* Multi-AZ VPC architecture
* Amazon EKS with Kubernetes 1.35
* Three EC2 managed worker nodes
* EKS Fargate for application workloads
* Amazon EBS CSI managed add-on
* EKS Pod Identity for storage permissions
* Encrypted `gp3` persistent volumes
* Replicated MySQL deployment using Helm
* Jenkins Multibranch Pipeline
* Manual approval gates for infrastructure apply and destroy
* Automated infrastructure verification
* Controlled teardown and post-destroy validation

---

## Technology Stack

| Area                   | Technology                     |
| ---------------------- | ------------------------------ |
| Cloud                  | AWS                            |
| Infrastructure as Code | Terraform                      |
| Kubernetes             | Amazon EKS                     |
| Compute                | EC2 Managed Nodes, EKS Fargate |
| Networking             | Amazon VPC                     |
| Persistent Storage     | Amazon EBS `gp3`               |
| Kubernetes Storage     | EBS CSI Driver                 |
| Database               | MySQL                          |
| Package Management     | Helm                           |
| CI/CD                  | Jenkins                        |
| Remote State           | Amazon S3                      |
| Identity               | AWS IAM, EKS Pod Identity      |
| Automation             | GNU Make                       |
| Source Control         | GitHub, GitLab                 |

---

## Repository Structure

```text
terraform-eks-multi-env-platform/
├── backend/
│   ├── dev.hcl
│   ├── test.hcl
│   └── staging.hcl
├── bootstrap/
│   └── backend-state/
├── environments/
│   ├── dev.tfvars
│   ├── test.tfvars
│   └── staging.tfvars
├── helm/
│   └── mysql-values.yaml
├── jenkins-controller/
│   ├── Dockerfile
│   ├── docker-compose.yml
│   └── README.md
├── scripts/
│   └── verify.sh
├── docs/
│   ├── architecture/
│   ├── images/
│   └── runbooks/
│       └── deployment.md
├── Jenkinsfile
├── Makefile
├── versions.tf
├── providers.tf
├── variables.tf
├── locals.tf
├── vpc.tf
├── eks.tf
├── ebs-csi.tf
├── storage.tf
├── mysql.tf
├── outputs.tf
└── README.md
```

---

## Multi-Environment Design

The same Terraform root configuration is reused for all environments.

```text
Terraform Configuration
        |
        +-------------------+
        |         |         |
        v         v         v
       DEV       TEST     STAGING
```

Environment-specific configuration is stored in:

```text
environments/<environment>.tfvars
```

Remote-state configuration is stored in:

```text
backend/<environment>.hcl
```

Each environment uses a separate S3 state key.

```text
terraform-eks-multi-env-platform/
├── dev/terraform.tfstate
├── test/terraform.tfstate
└── staging/terraform.tfstate
```

This keeps environments logically isolated while avoiding duplicated Terraform code.

---

## Networking

Each environment provisions a dedicated VPC across three Availability Zones.

```text
VPC
├── Public Subnet — AZ 1
├── Public Subnet — AZ 2
├── Public Subnet — AZ 3
├── Private Subnet — AZ 1
├── Private Subnet — AZ 2
└── Private Subnet — AZ 3
```

EKS worker nodes run in private subnets.

A NAT Gateway provides outbound connectivity for private workloads.

The EKS public API endpoint is restricted to explicitly allowed CIDR ranges rather than exposed globally.

---

## Amazon EKS

Each environment provisions:

```text
Amazon EKS
├── Managed Node Group
│   ├── EC2 Worker 1
│   ├── EC2 Worker 2
│   └── EC2 Worker 3
│
└── Fargate Profile
    └── namespace: my-app
```

The EC2 managed node group runs stateful and platform workloads.

The Fargate profile is scoped to the `my-app` namespace for serverless application workloads.

---

## Persistent Storage

MySQL runs on the EC2 managed node group because it requires EBS-backed persistent storage.

Storage flow:

```text
MySQL
  |
  v
PersistentVolumeClaim
  |
  v
gp3 StorageClass
  |
  v
EBS CSI Driver
  |
  v
Amazon EBS
```

The custom `gp3` StorageClass provides:

* encrypted volumes
* dynamic provisioning
* `WaitForFirstConsumer`
* volume expansion

The EBS CSI Driver uses **EKS Pod Identity** to access AWS storage APIs.

---

## MySQL

MySQL is deployed through Helm using a replicated topology.

```text
MySQL
├── Primary
├── Secondary 1
└── Secondary 2
```

Each instance receives persistent `gp3` storage.

Configuration is maintained in:

```text
helm/mysql-values.yaml
```

MySQL credentials are injected at runtime and are not committed to the repository.

---

## Terraform Backend

Terraform state is stored in Amazon S3 with:

* server-side encryption
* public access blocking
* versioning
* TLS-only access
* native S3 state locking

The backend uses:

```hcl
backend "s3" {
  encrypt      = true
  use_lockfile = true
}
```

Backend infrastructure is managed independently from the EKS platform so application teardown cannot accidentally remove its own state backend.

---

## Jenkins CI/CD

The project uses a Jenkins Multibranch Pipeline.

Supported environments:

```text
dev
test
staging
```

Supported actions:

```text
plan
apply
destroy
```

Pipeline flow:

```text
Checkout
   |
   v
Validate Parameters
   |
   v
Tooling Check
   |
   v
Terraform Format Check
   |
   v
AWS Authentication Check
   |
   v
Terraform Init
   |
   v
Terraform Validate
   |
   v
Terraform Plan
   |
   +-----------------------------+
   |                             |
   v                             v
PLAN                           APPLY
                                 |
                                 v
                           Manual Approval
                                 |
                                 v
                          Terraform Apply
                                 |
                                 v
                         Infrastructure Verify
```

Destroy operations use a separate reviewed destroy plan followed by manual approval.

Terraform plan files are not archived because they may contain sensitive values.

---

## Jenkins Controller

The Jenkins controller is containerized and reproducible.

```text
jenkins-controller/
├── Dockerfile
├── docker-compose.yml
└── README.md
```

The controller image includes pinned versions of:

* Terraform
* AWS CLI
* kubectl
* Helm
* Git
* GNU Make

Jenkins configuration is persisted using an external `jenkins_home` Docker volume.

The host Docker socket is intentionally not mounted because this Terraform pipeline does not require Docker daemon access.

See:

```text
jenkins-controller/README.md
```

---

## Deployment

### Prerequisites

Install:

```text
Terraform
AWS CLI
kubectl
Helm
Git
GNU Make
```

Verify AWS authentication:

```bash
aws sts get-caller-identity
```

---

### Initialize an Environment

DEV:

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/dev.hcl"
```

---

### Validate

```bash
terraform fmt -check -recursive
terraform validate
```

---

### Plan

```bash
terraform plan \
  -var-file="environments/dev.tfvars"
```

---

### Apply

```bash
terraform apply \
  -var-file="environments/dev.tfvars"
```

For routine delivery, the Jenkins pipeline is the preferred deployment path.

---

## Makefile

Common operations are available through the repository Makefile.

```bash
make init ENV=dev
make fmt-check
make validate
make plan ENV=dev
make show-plan ENV=dev
make apply ENV=dev
make kubeconfig ENV=dev
make verify ENV=dev
make clean ENV=dev
```

---

## Verification

After deployment:

```bash
aws eks update-kubeconfig \
  --name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

Verify worker nodes:

```bash
kubectl get nodes -o wide
```

Verify Fargate:

```bash
aws eks list-fargate-profiles \
  --cluster-name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

Verify EBS CSI:

```bash
aws eks describe-addon \
  --cluster-name terraform-eks-multi-env-platform-dev \
  --addon-name aws-ebs-csi-driver \
  --region ca-central-1 \
  --query 'addon.status' \
  --output text
```

Verify MySQL:

```bash
kubectl get pods -n mysql -o wide
```

Verify persistent storage:

```bash
kubectl get pvc -n mysql
kubectl get storageclass
```

Automated verification:

```bash
make verify ENV=dev
```

---

## Drift Detection

After a successful deployment:

```bash
terraform plan \
  -var-file="environments/dev.tfvars"
```

A converged environment should report:

```text
No changes. Your infrastructure matches the configuration.
```

---

## Controlled Teardown

Infrastructure destruction should preferably run through Jenkins using:

```text
ENVIRONMENT = dev
ACTION      = destroy
```

The workflow is:

```text
Destroy Plan
     |
     v
Review
     |
     v
Manual Approval
     |
     v
Terraform Destroy
```

For local administration:

```bash
terraform plan \
  -destroy \
  -var-file="environments/dev.tfvars"
```

followed by:

```bash
terraform destroy \
  -var-file="environments/dev.tfvars"
```

---

## Post-Destroy Validation

Confirm Terraform has no remaining managed objects:

```bash
terraform state list
```

Confirm there is nothing else to destroy:

```bash
terraform plan \
  -destroy \
  -var-file="environments/dev.tfvars"
```

Expected:

```text
No changes. No objects need to be destroyed.
```

Dynamically provisioned storage should also be checked for orphaned volumes before considering an environment fully retired.

---

## Security

The following must never be committed:

* AWS access keys
* AWS secret access keys
* session tokens
* database passwords
* GitHub or GitLab tokens
* private SSH keys
* Jenkins credential values
* kubeconfig credentials
* Terraform state
* Terraform binary plan files
* Jenkins backups

Security controls implemented in this project include:

* private EKS worker nodes
* restricted EKS public API CIDRs
* encrypted Terraform state
* encrypted EBS volumes
* EKS Pod Identity
* Jenkins-managed credentials
* manual apply approvals
* manual destroy approvals
* no Docker socket exposure from Jenkins

For production environments, short-lived AWS authentication through federation or role assumption should replace long-lived CI/CD access keys.

---

## Operational Documentation

Detailed deployment and teardown procedures are available in:

```text
docs/runbooks/deployment.md
```

Jenkins controller documentation:

```text
jenkins-controller/README.md
```

Architecture assets:

```text
docs/architecture/
```

Validation evidence:

```text
docs/images/
```

---

## Engineering Decisions

| Decision                            | Rationale                                      |
| ----------------------------------- | ---------------------------------------------- |
| Shared Terraform root configuration | Avoid environment code duplication             |
| Separate tfvars                     | Environment-specific configuration             |
| Separate S3 state keys              | State isolation                                |
| Native S3 locking                   | Prevent concurrent state modification          |
| Private worker nodes                | Reduce public exposure                         |
| EC2 + Fargate                       | Support both stateful and serverless workloads |
| MySQL on EC2                        | Required for EBS-backed persistence            |
| EBS CSI                             | Kubernetes-native dynamic storage provisioning |
| EKS Pod Identity                    | Avoid embedded AWS credentials                 |
| Pinned EKS add-ons                  | Predictable upgrades and Terraform plans       |
| Jenkins approval gates              | Protect infrastructure changes                 |
| Saved Terraform plans               | Apply reviewed changes                         |
| Separate backend bootstrap          | Protect Terraform state lifecycle              |

---

## Production Considerations

Further production hardening may include:

* private-only EKS API access
* short-lived AWS CI/CD authentication
* ephemeral Jenkins agents
* AWS Secrets Manager
* automated policy and security scanning
* centralized logging and monitoring
* workload ingress and TLS
* backup and restore automation
* GitOps-based application delivery
* automated infrastructure tests
* cost estimation and policy enforcement

---

## Documentation

For detailed operational instructions, see:

* `docs/runbooks/deployment.md`
* `jenkins-controller/README.md`

---

DevOps & Cloud Engineering
