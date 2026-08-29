# Deployment Runbook

## Terraform EKS Multi-Environment Platform

This runbook documents the deployment, validation, verification, CI/CD, and teardown procedures for the **Terraform EKS Multi-Environment Platform**.

The platform provisions a reusable Amazon EKS environment using Terraform and supports separate:

* development (`dev`)
* test (`test`)
* staging (`staging`)

environments.

The infrastructure includes:

* Amazon VPC
* public and private subnets across three Availability Zones
* NAT Gateway
* Amazon EKS
* three EC2 managed worker nodes
* an EKS Fargate profile for application workloads
* Amazon EBS CSI Driver
* EKS Pod Identity
* encrypted `gp3` persistent storage
* replicated MySQL deployed with Helm
* encrypted and versioned S3 Terraform remote state
* native S3 Terraform state locking
* Jenkins-based Terraform CI/CD

---

# 1. Architecture Overview

The deployment flow is:

```text
Engineer
   |
   v
GitHub / GitLab
   |
   v
Jenkins
   |
   +----------------------------+
   |                            |
   | Terraform                  |
   | AWS CLI                    |
   | kubectl                    |
   | Helm                       |
   | Make                       |
   +----------------------------+
                |
                v
        Terraform S3 Backend
                |
                v
               AWS
                |
                v
              VPC
                |
        +-------+-------+
        |               |
        v               v
 Public Subnets    Private Subnets
                        |
                        v
                       EKS
              +---------+---------+
              |                   |
              v                   v
      EC2 Managed Nodes       Fargate
              |                   |
              |                   +--> my-app namespace
              |
              +--> MySQL
              |
              +--> EBS CSI
                        |
                        v
                  Encrypted gp3
                  EBS Volumes
```

---

# 2. Repository Structure

Relevant deployment files are organized approximately as follows:

```text
terraform-eks-multi-env-platform/
├── backend/
│   ├── dev.hcl
│   ├── test.hcl
│   └── staging.hcl
│
├── bootstrap/
│   └── backend-state/
│
├── environments/
│   ├── dev.tfvars
│   ├── test.tfvars
│   └── staging.tfvars
│
├── helm/
│   └── mysql-values.yaml
│
├── jenkins-controller/
│   ├── Dockerfile
│   ├── docker-compose.yml
│   └── README.md
│
├── scripts/
│   └── verify.sh
│
├── docs/
│   ├── architecture/
│   ├── images/
│   └── runbooks/
│       └── deployment.md
│
├── Jenkinsfile
├── Makefile
├── versions.tf
├── variables.tf
├── locals.tf
├── providers.tf
├── vpc.tf
├── eks.tf
├── ebs-csi.tf
├── storage.tf
├── mysql.tf
├── outputs.tf
└── README.md
```

---

# 3. Prerequisites

Before deploying the platform, ensure the execution environment contains:

```text
Terraform
AWS CLI
kubectl
Helm
Git
GNU Make
```

The Jenkins controller uses pinned versions of these tools to provide a reproducible CI/CD environment.

For local administration, verify the tools with:

```bash
terraform version
aws --version
kubectl version --client
helm version --short
git --version
make --version
```

---

# 4. AWS Authentication

Terraform requires authenticated AWS access.

Verify authentication before deployment:

```bash
aws sts get-caller-identity
```

Do not publish the output of this command because it contains AWS account and IAM identity information.

For the portfolio/lab implementation, Jenkins credentials are used for AWS authentication.

A production implementation should preferably use:

```text
Jenkins
   |
   v
Dedicated CI identity
   |
   v
AssumeRole / Federation
   |
   v
Short-lived AWS credentials
```

Long-lived administrator credentials should not be used for production infrastructure delivery.

---

# 5. Sensitive Information

Never commit the following:

```text
AWS access keys
AWS secret access keys
AWS session tokens
MySQL passwords
GitHub tokens
GitLab tokens
Jenkins credential values
private SSH keys
.pem files
kubeconfig credentials
Terraform state
Terraform binary plan files
```

Terraform state may contain sensitive values even when the corresponding Terraform variable is declared `sensitive`.

---

# 6. Terraform Remote-State Bootstrap

The application infrastructure uses an S3 backend.

The backend must exist before Terraform can store its own state there.

This creates a two-stage Terraform architecture:

```text
Bootstrap Terraform
       |
       v
S3 Backend
       |
       v
Application Terraform
       |
       v
AWS Infrastructure
```

The backend is intentionally managed separately from the application infrastructure.

---

# 7. Backend Characteristics

The S3 state backend is configured with:

* public access blocked
* server-side encryption
* bucket versioning
* TLS-only access policy
* Terraform native S3 locking
* separate state keys per environment

The main Terraform backend configuration uses:

```hcl
backend "s3" {
  encrypt      = true
  use_lockfile = true
}
```

Native S3 locking avoids requiring a separate DynamoDB locking table.

---

# 8. Environment State Separation

Each environment has a dedicated backend configuration.

Conceptually:

```text
S3 Backend
│
└── terraform-eks-multi-env-platform/
    ├── dev/
    │   └── terraform.tfstate
    │
    ├── test/
    │   └── terraform.tfstate
    │
    └── staging/
        └── terraform.tfstate
```

This prevents a development deployment from accidentally modifying test or staging state.

---

# 9. Initialize an Environment

## Development

Run from the repository root:

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/dev.hcl"
```

## Test

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/test.hcl"
```

## Staging

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/staging.hcl"
```

The `-reconfigure` option is important when switching between environment backends.

---

# 10. Format Terraform

Before validation:

```bash
terraform fmt -recursive
```

For CI validation without modifying files:

```bash
terraform fmt -check -recursive
```

A successful format check normally produces no output.

---

# 11. Validate Terraform

Run:

```bash
terraform validate
```

Expected:

```text
Success! The configuration is valid.
```

Validation should pass before generating an infrastructure plan.

---

# 12. Development Plan

Initialize DEV:

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/dev.hcl"
```

Generate a plan:

```bash
terraform plan \
  -var-file="environments/dev.tfvars"
```

Review the output carefully before applying.

Check especially:

* AWS region
* environment name
* VPC CIDR
* subnet ranges
* EKS version
* node instance types
* EKS API allowed CIDRs
* MySQL persistence
* EBS configuration
* Fargate selector

---

# 13. EKS API Access

The EKS API should not be permanently exposed using:

```text
0.0.0.0/0
```

The environment configuration should restrict access to trusted addresses.

Conceptually:

```hcl
cluster_endpoint_public_access_cidrs = [
  "ADMIN_PUBLIC_IP/32",
  "JENKINS_PUBLIC_IP/32"
]
```

The Jenkins IP is required because Terraform's Kubernetes and Helm providers communicate with the EKS API from the Jenkins execution environment.

---

# 14. Deploy Development

After reviewing the plan:

```bash
terraform apply \
  -var-file="environments/dev.tfvars"
```

Terraform provisions the infrastructure in dependency order.

Conceptually:

```text
VPC
 ↓
Subnets
 ↓
IAM
 ↓
EKS
 ↓
Managed Node Group
 ↓
Fargate
 ↓
EKS Add-ons
 ↓
EBS CSI
 ↓
StorageClass
 ↓
MySQL Helm Release
 ↓
PVCs
 ↓
EBS Volumes
```

---

# 15. VPC Architecture

The VPC spans three Availability Zones.

It contains:

```text
VPC
├── Public Subnet — AZ 1
├── Public Subnet — AZ 2
├── Public Subnet — AZ 3
│
├── Private Subnet — AZ 1
├── Private Subnet — AZ 2
└── Private Subnet — AZ 3
```

EKS worker nodes run in private subnets.

A NAT Gateway provides controlled outbound Internet connectivity for workloads in private subnets.

---

# 16. EKS Architecture

The cluster uses two compute models.

## EC2 Managed Node Group

Three EC2 worker nodes provide compute for platform and stateful workloads.

The node group is intended for workloads such as:

```text
MySQL
EBS CSI
platform components
stateful workloads
```

## Fargate

The Fargate profile selects only:

```text
my-app
```

namespace workloads.

Conceptually:

```text
EKS
├── EC2 Managed Node Group
│   ├── Worker 1
│   ├── Worker 2
│   └── Worker 3
│
└── Fargate Profile
    └── namespace = my-app
```

---

# 17. Why MySQL Does Not Run on Fargate

MySQL requires persistent EBS-backed storage.

The architecture therefore keeps MySQL on EC2 managed worker nodes.

The Fargate selector is limited to:

```text
my-app
```

while MySQL runs in:

```text
mysql
```

This ensures MySQL pods are scheduled onto EC2 nodes where EBS volumes can be attached.

---

# 18. Configure Local kubectl Access

After deployment:

```bash
aws eks update-kubeconfig \
  --name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

Verify:

```bash
kubectl config current-context
```

Then:

```bash
kubectl get nodes
```

Expected:

```text
3 Ready worker nodes
```

---

# 19. Verify EKS Cluster

Run:

```bash
aws eks describe-cluster \
  --name terraform-eks-multi-env-platform-dev \
  --region ca-central-1 \
  --query 'cluster.status' \
  --output text
```

Expected:

```text
ACTIVE
```

---

# 20. Verify Managed Nodes

Run:

```bash
kubectl get nodes -o wide
```

Expected:

```text
3 nodes
STATUS = Ready
```

---

# 21. Verify Fargate Profile

Run:

```bash
aws eks list-fargate-profiles \
  --cluster-name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

The environment should contain its configured Fargate profile.

---

# 22. Verify EBS CSI Driver

Check the managed EKS add-on:

```bash
aws eks describe-addon \
  --cluster-name terraform-eks-multi-env-platform-dev \
  --addon-name aws-ebs-csi-driver \
  --region ca-central-1 \
  --query 'addon.status' \
  --output text
```

Expected:

```text
ACTIVE
```

Check Kubernetes CSI components:

```bash
kubectl get pods \
  -n kube-system | grep ebs
```

The EBS CSI controller and node components should be running.

---

# 23. Persistent Storage Flow

The storage architecture is:

```text
MySQL Helm Chart
       |
       v
PersistentVolumeClaim
       |
       v
gp3 StorageClass
       |
       v
ebs.csi.aws.com
       |
       v
EBS CSI Driver
       |
       v
AWS EBS API
       |
       v
Encrypted gp3 Volume
       |
       v
EC2 Worker Node
       |
       v
MySQL Pod
```

---

# 24. Verify StorageClass

Run:

```bash
kubectl get storageclass
```

The project `gp3` StorageClass should use:

```text
ebs.csi.aws.com
```

The StorageClass is configured for:

* encrypted volumes
* `gp3`
* `WaitForFirstConsumer`
* volume expansion

---

# 25. Verify MySQL

MySQL runs in:

```text
mysql
```

namespace.

Check:

```bash
kubectl get pods \
  -n mysql \
  -o wide
```

Expected:

```text
1 primary
2 secondaries
```

for a total of:

```text
3 MySQL pods
```

All should reach:

```text
Running
```

status.

---

# 26. Verify MySQL PVCs

Run:

```bash
kubectl get pvc \
  -n mysql
```

Expected:

```text
3 PVCs
STATUS = Bound
STORAGECLASS = gp3
```

The default project configuration provisions `8Gi` for each MySQL persistent volume.

---

# 27. Verify MySQL Services

Run:

```bash
kubectl get services \
  -n mysql
```

Confirm that the expected MySQL services exist.

---

# 28. Automated Verification

The repository contains:

```text
scripts/verify.sh
```

Run:

```bash
./scripts/verify.sh dev
```

or use the repository Makefile:

```bash
make verify ENV=dev
```

The verification process checks:

```text
AWS authentication
EKS cluster
kubectl context
worker nodes
Fargate
EBS CSI add-on
EBS CSI pods
MySQL namespace
MySQL pods
PVCs
StorageClasses
MySQL services
```

---

# 29. Makefile Workflow

The repository Makefile provides consistent operational commands.

Initialize:

```bash
make init ENV=dev
```

Format:

```bash
make fmt
```

Check formatting:

```bash
make fmt-check
```

Validate:

```bash
make validate
```

Plan:

```bash
make plan ENV=dev
```

Show saved plan:

```bash
make show-plan ENV=dev
```

Apply:

```bash
make apply ENV=dev
```

Configure kubeconfig:

```bash
make kubeconfig ENV=dev
```

Verify:

```bash
make verify ENV=dev
```

Clean temporary plan files:

```bash
make clean ENV=dev
```

---

# 30. Jenkins Deployment Workflow

The recommended infrastructure delivery path uses Jenkins rather than manually applying Terraform from an administrator workstation.

The Jenkins pipeline supports:

```text
ENVIRONMENT
├── dev
├── test
└── staging

ACTION
├── plan
├── apply
└── destroy
```

---

# 31. Jenkins PLAN Workflow

Select:

```text
ENVIRONMENT = dev
ACTION      = plan
```

Jenkins executes:

```text
Checkout
   ↓
Validate Parameters
   ↓
Tooling Check
   ↓
Format Check
   ↓
AWS Identity Check
   ↓
Terraform Init
   ↓
Terraform Validate
   ↓
Terraform Plan
```

A plan operation does not modify AWS infrastructure.

---

# 32. Jenkins APPLY Workflow

Select:

```text
ENVIRONMENT = dev
ACTION      = apply
```

The pipeline executes:

```text
Terraform Plan
      |
      v
Manual Approval
      |
      v
Terraform Apply
      |
      v
Infrastructure Verification
```

The manual approval separates automatic validation from infrastructure modification.

---

# 33. Jenkins DESTROY Workflow

Select:

```text
ENVIRONMENT = dev
ACTION      = destroy
```

The pipeline executes:

```text
Terraform Destroy Plan
      |
      v
Human Review
      |
      v
Manual Approval
      |
      v
Apply Saved Destroy Plan
```

Destructive infrastructure operations should never occur automatically simply because code was pushed.

---

# 34. MySQL Credentials

MySQL passwords are not stored in Terraform source files.

Jenkins manages:

```text
mysql-root-password
mysql-app-password
```

and exposes them to Terraform as:

```text
TF_VAR_mysql_root_password
TF_VAR_mysql_password
```

Terraform passes the values to the Helm provider, which configures the MySQL release.

Conceptually:

```text
Jenkins Credentials
       |
       v
TF_VAR_* variables
       |
       v
Terraform
       |
       v
Helm Provider
       |
       v
MySQL Helm Chart
       |
       v
Kubernetes Secret
```

Never document actual password values.

---

# 35. Terraform State Locking

The S3 backend uses:

```hcl
use_lockfile = true
```

to protect state against concurrent modifications.

If Terraform reports a lock error, first verify:

```text
No Jenkins pipeline is running
No local Terraform process is running
No other administrator is applying the same environment
```

Do not immediately use:

```bash
terraform force-unlock
```

State locking exists to protect infrastructure consistency.

---

# 36. Zero-Drift Validation

After a successful deployment, run another plan:

```bash
terraform plan \
  -var-file="environments/dev.tfvars"
```

A fully converged environment should report:

```text
No changes. Your infrastructure matches the configuration.
```

This provides evidence that the deployed infrastructure matches Terraform's desired state.

---

# 37. Safe Environment Teardown

Infrastructure teardown must use the same environment backend that was used for deployment.

For DEV:

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/dev.hcl"
```

Generate a destroy plan:

```bash
terraform plan \
  -destroy \
  -var-file="environments/dev.tfvars"
```

Review every resource marked for destruction.

Then destroy:

```bash
terraform destroy \
  -var-file="environments/dev.tfvars"
```

The preferred CI/CD method is the Jenkins `destroy` action because it provides a saved destroy plan and manual approval.

---

# 38. Verify Environment Destruction

After destroying DEV:

```bash
aws eks describe-cluster \
  --name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

Expected:

```text
ResourceNotFoundException
```

Verify EC2 nodes:

```bash
aws ec2 describe-instances \
  --region ca-central-1 \
  --filters \
    "Name=tag:eks:cluster-name,Values=terraform-eks-multi-env-platform-dev" \
    "Name=instance-state-name,Values=pending,running,stopping,stopped" \
  --query 'Reservations[].Instances[].{ID:InstanceId,State:State.Name}' \
  --output table
```

Expected:

```text
No project worker instances
```

---

# 39. Verify Terraform State After Destroy

Initialize the correct backend:

```bash
terraform init \
  -reconfigure \
  -backend-config="backend/dev.hcl"
```

Run:

```bash
terraform state list
```

After a complete destroy, no DEV managed resources should remain.

Confirm:

```bash
terraform plan \
  -destroy \
  -var-file="environments/dev.tfvars"
```

Expected:

```text
No changes. No objects need to be destroyed.
```

Do not use a normal Terraform plan as a teardown verification expecting zero changes.

Because the Terraform configuration still describes the desired platform, a normal plan after destruction will correctly propose recreating the infrastructure.

---

# 40. Check for Orphaned EBS Volumes

Kubernetes dynamically provisioned EBS volumes may require additional lifecycle attention depending on the PersistentVolume reclaim behavior and the sequence in which Kubernetes resources are removed.

After destroying an environment, check for unattached project volumes.

DEV:

```bash
aws ec2 describe-volumes \
  --region ca-central-1 \
  --filters \
    "Name=status,Values=available" \
    "Name=tag:KubernetesCluster,Values=terraform-eks-multi-env-platform-dev" \
  --query 'Volumes[].{ID:VolumeId,Size:Size,State:State}' \
  --output table
```

TEST:

```bash
aws ec2 describe-volumes \
  --region ca-central-1 \
  --filters \
    "Name=status,Values=available" \
    "Name=tag:KubernetesCluster,Values=terraform-eks-multi-env-platform-test" \
  --query 'Volumes[].{ID:VolumeId,Size:Size,State:State}' \
  --output table
```

Only delete a volume after positively identifying it as belonging to a retired project environment and confirming that its data is no longer required.

Never run broad deletion commands against every unattached EBS volume in an AWS account.

---

# 41. Do Not Destroy the Backend First

The correct teardown order is:

```text
Application workloads
       ↓
Kubernetes resources
       ↓
EKS
       ↓
EC2 nodes
       ↓
Networking
       ↓
Verify environment state
       ↓
Check orphaned storage
       ↓
Backend cleanup — only if intentionally retiring the project
```

Do not delete the S3 state backend before destroying infrastructure managed through that state.

---

# 42. Jenkins Controller Teardown

Once all Jenkins-managed infrastructure operations are complete, the Jenkins server can be retired.

On the Jenkins host:

```bash
cd ~/terraform-eks-multi-env-platform/jenkins-controller
```

Check:

```bash
docker compose ps
```

Stop Jenkins:

```bash
docker compose stop
```

If Jenkins configuration must be preserved, back up the external:

```text
jenkins_home
```

volume before destroying the compute server.

Jenkins backups must remain private because they may contain credential and security information.

---

# 43. Troubleshooting — Backend Bucket Does Not Exist

Symptom:

```text
Error configuring S3 Backend
bucket does not exist
```

Cause:

The application Terraform configuration is being initialized before the remote-state backend has been bootstrapped.

Resolution:

```bash
cd bootstrap/backend-state
```

Initialize:

```bash
terraform init
```

Plan:

```bash
terraform plan
```

Apply:

```bash
terraform apply
```

Then return to the repository root and initialize the desired environment backend.

---

# 44. Troubleshooting — Jenkins Cannot Access EKS

Possible cause:

The Jenkins public IP is not included in:

```text
cluster_endpoint_public_access_cidrs
```

Verify the environment configuration contains both trusted administration and Jenkins addresses.

Do not solve this permanently by configuring:

```text
0.0.0.0/0
```

---

# 45. Troubleshooting — PVC Remains Pending

Check:

```bash
kubectl describe pvc \
  -n mysql
```

Check EBS CSI:

```bash
kubectl get pods \
  -n kube-system | grep ebs
```

Check the managed add-on:

```bash
aws eks describe-addon \
  --cluster-name terraform-eks-multi-env-platform-dev \
  --addon-name aws-ebs-csi-driver \
  --region ca-central-1
```

Potential causes include:

```text
EBS CSI unavailable
Pod Identity / IAM permissions
StorageClass configuration
pod scheduling
node availability
Availability Zone constraints
```

---

# 46. Troubleshooting — MySQL Scheduled Incorrectly

MySQL should run on EC2 managed nodes.

The Fargate selector must remain scoped to:

```text
my-app
```

and MySQL must remain in:

```text
mysql
```

Check:

```bash
kubectl get pods \
  -n mysql \
  -o wide
```

Verify that MySQL pods are assigned to the EC2 worker nodes.

---

# 47. Troubleshooting — Helm Cannot Reach EKS

Verify AWS authentication:

```bash
aws sts get-caller-identity
```

Update kubeconfig:

```bash
aws eks update-kubeconfig \
  --name terraform-eks-multi-env-platform-dev \
  --region ca-central-1
```

Test:

```bash
kubectl get nodes
```

The Terraform Kubernetes and Helm providers use AWS authentication to obtain EKS tokens, so AWS CLI must be available in the Terraform execution environment.

---

# 48. Troubleshooting — Kubernetes Provider Tries localhost

A Kubernetes provider failure similar to:

```text
http://localhost
connection refused
```

can occur if the provider cannot resolve the EKS endpoint during planning.

The provider configuration uses EKS module outputs directly for:

```text
cluster endpoint
cluster certificate authority data
cluster name
```

and uses:

```text
aws eks get-token
```

for authentication.

This avoids deferring EKS connection data unnecessarily during Terraform planning.

---

# 49. EKS Add-on Version Management

EKS add-ons are pinned to tested versions rather than automatically selecting the newest available release during every Terraform operation.

This provides:

```text
repeatability
predictable plans
controlled upgrades
reduced unexpected drift
```

Add-on upgrades should be deliberate changes that are tested before being promoted across environments.

---

# 50. Deployment Promotion Strategy

A safe multi-environment promotion model is:

```text
Terraform Change
      |
      v
DEV
      |
      | validate
      v
TEST
      |
      | validate
      v
STAGING
      |
      | validate
      v
Production-ready change
```

The environments reuse the same Terraform root configuration while providing different environment-specific variables and remote-state keys.

This reduces configuration duplication while preserving environment isolation.

---

# 51. Git Workflow

Infrastructure changes use:

```text
main
 |
 develop
 |
 feature/*
```

Feature branches are merged into `develop` using:

```bash
git merge --no-ff feature/BRANCH_NAME
```

This preserves the logical feature boundary in Git history.

Once the project is validated:

```text
develop
   |
   v
main
```

is also merged using:

```bash
git merge --no-ff develop
```

---

# 52. Why `--no-ff` Is Used

The project intentionally preserves merge commits.

For example:

```text
develop
 |
 * merge: integrate Jenkins Terraform pipeline into develop
 |\
 | * Jenkins feature commits
 |/
 |
 * previous feature
```

This provides a clearer audit trail showing when major infrastructure capabilities were integrated.

---

# 53. Deployment Evidence

Useful technical evidence includes:

```text
Terraform plan
EKS ACTIVE
three Ready EC2 workers
Fargate profile
EBS CSI ACTIVE
three MySQL pods
three Bound PVCs
S3 remote state
Jenkins pipeline success
zero-drift Terraform plan
controlled destroy
Git feature history
```

Store sanitized screenshots under:

```text
docs/images/
```

Do not publish screenshots containing:

```text
AWS credentials
AWS account identifiers where unnecessary
IAM ARNs where unnecessary
MySQL passwords
Jenkins credentials
Git tokens
personal public IP addresses
Terraform state
kubeconfig credentials
```

---

# 54. Cost Management

EKS environments should not remain deployed solely for portfolio purposes.

The major cost-producing resources include:

```text
EKS control plane
EC2 worker nodes
NAT Gateway
EBS volumes
public IPv4 resources
network transfer
Jenkins compute
```

A practical learning workflow is:

```text
Deploy environment
      |
      v
Validate
      |
      v
Capture evidence
      |
      v
Destroy
      |
      v
Verify cleanup
```

---

# 55. Final Operational Checklist

## Before Deployment

```text
[ ] Correct Git branch
[ ] Terraform formatted
[ ] Terraform validated
[ ] AWS authentication confirmed
[ ] Correct backend selected
[ ] Correct tfvars selected
[ ] Trusted EKS API CIDRs configured
[ ] Required Jenkins credentials configured
```

## Before Apply

```text
[ ] Terraform plan reviewed
[ ] Environment confirmed
[ ] No unexpected destroys
[ ] No unexpected replacements
[ ] AWS region confirmed
[ ] Sensitive values not exposed
```

## After Apply

```text
[ ] EKS ACTIVE
[ ] 3 worker nodes Ready
[ ] Fargate profile ACTIVE
[ ] EBS CSI ACTIVE
[ ] MySQL pods Running
[ ] PVCs Bound
[ ] gp3 StorageClass present
[ ] Verification script successful
[ ] Zero-drift plan successful
```

## Before Destroy

```text
[ ] Correct environment confirmed
[ ] Important evidence captured
[ ] Persistent data no longer required
[ ] No concurrent Terraform operation
[ ] Destroy plan reviewed
[ ] Manual approval provided
```

## After Destroy

```text
[ ] Terraform destroy successful
[ ] EKS cluster absent
[ ] Worker nodes absent
[ ] NAT Gateway absent
[ ] Load balancers absent
[ ] Terraform state empty
[ ] Destroy plan reports nothing remaining
[ ] Orphaned EBS volumes checked
[ ] Other chargeable resources checked
```

---

# 56. Deployment Lifecycle Summary

The complete infrastructure lifecycle is:

```text
Git
 |
 v
Feature Branch
 |
 v
Terraform Format
 |
 v
Terraform Validate
 |
 v
Environment Backend
 |
 v
Terraform Plan
 |
 v
Review
 |
 v
Manual Approval
 |
 v
Terraform Apply
 |
 v
AWS VPC
 |
 v
Amazon EKS
 |
 +-------------------+
 |                   |
 v                   v
EC2                Fargate
 |
 v
EBS CSI
 |
 v
Encrypted gp3
 |
 v
MySQL
 |
 v
Infrastructure Verification
 |
 v
Zero-Drift Plan
 |
 v
Operational Evidence
 |
 v
Destroy Plan
 |
 v
Manual Approval
 |
 v
Terraform Destroy
 |
 v
AWS Cleanup Verification
```

This runbook demonstrates the full lifecycle of the platform rather than deployment alone: **provisioning, validation, persistent storage, CI/CD delivery, verification, drift detection, controlled teardown, and cost cleanup**.
