# Jenkins Terraform Controller

This directory contains the reproducible Jenkins controller used to run the Terraform CI/CD pipeline for the **Terraform EKS Multi-Environment Platform**.

The Jenkins controller is containerized and includes all infrastructure delivery tools required by the pipeline.

## Purpose

The goal of this Jenkins controller is to provide a consistent CI/CD execution environment for Terraform infrastructure operations.

Instead of manually installing Terraform, AWS CLI, `kubectl`, Helm, and other dependencies directly on the Jenkins server, the controller image installs and pins the required tooling during the Docker image build.

This makes the Jenkins environment:

* reproducible
* portable
* version-controlled
* easier to rebuild
* easier to audit
* independent of manual server configuration

The Jenkins controller runs on a DigitalOcean Droplet using Docker Compose.

---

## Directory Structure

```text
jenkins-controller/
├── Dockerfile
├── docker-compose.yml
└── README.md
```

### `Dockerfile`

Builds the custom Jenkins controller image and installs the required infrastructure tools.

### `docker-compose.yml`

Runs the Jenkins controller container and mounts the persistent Jenkins home volume.

### `README.md`

Documents the controller architecture, deployment process, tooling, persistence, security, and operational procedures.

---

# Architecture

```text
GitHub / GitLab
      |
      | source code + Jenkinsfile
      v
DigitalOcean Droplet
      |
      v
Docker Compose
      |
      v
Custom Jenkins Controller
      |
      +-----------------------------+
      |                             |
      | Terraform                   |
      | AWS CLI                     |
      | kubectl                     |
      | Helm                        |
      | Git                         |
      | Make                        |
      |                             |
      +-----------------------------+
                    |
                    v
                  AWS
                    |
                    v
           Terraform Infrastructure
                    |
                    v
             Amazon EKS Platform
```

The Jenkins controller does not provision infrastructure by itself.

Instead, it executes the repository-level `Jenkinsfile`, which runs Terraform against the required environment.

---

# Custom Jenkins Image

The controller uses a custom image built from:

```dockerfile
jenkins/jenkins:2.568.2-jdk21
```

The image includes the following tools:

| Tool      | Version   |
| --------- | --------- |
| Jenkins   | `2.568.2` |
| Java      | JDK 21    |
| Terraform | `1.16.0`  |
| AWS CLI   | `2.36.34` |
| kubectl   | `1.35.6`  |
| Helm      | `3.21.0`  |
| Git       | `2.47.3`  |
| GNU Make  | `4.4.1`   |

These versions are pinned to make the controller deterministic and reproducible.

---

# Jenkins Plugins

The image installs the Jenkins plugins required by the Terraform pipeline:

```text
workflow-aggregator
workflow-multibranch
git
credentials-binding
ssh-agent
pipeline-stage-view
```

These plugins provide support for:

* Jenkins Pipelines
* Multibranch Pipelines
* Git integration
* Jenkins credentials
* SSH credentials
* pipeline stage visualization

---

# Dockerfile

The `Dockerfile` performs the following operations:

1. Starts from the official Jenkins JDK 21 image.
2. Installs operating-system packages.
3. Installs Terraform.
4. Verifies the Terraform archive checksum.
5. Installs AWS CLI.
6. Installs `kubectl`.
7. Verifies the `kubectl` checksum.
8. Installs Helm.
9. Verifies the Helm checksum.
10. Installs Jenkins plugins.
11. Returns execution to the non-root `jenkins` user.

This ensures the Jenkins runtime is built from source-controlled configuration instead of manually modifying a running Jenkins container.

---

# Docker Compose

The controller is started with Docker Compose.

The Compose configuration:

* builds the custom Jenkins image
* exposes Jenkins on port `8080`
* mounts persistent Jenkins data
* automatically restarts Jenkins unless explicitly stopped
* performs a Jenkins health check
* disables the initial setup wizard for an already configured Jenkins instance

The Jenkins home directory is mounted as:

```text
jenkins_home:/var/jenkins_home
```

The volume is configured as:

```yaml
external: true
```

This allows an existing Jenkins installation to be reused when rebuilding or replacing the Jenkins container.

---

# Persistent Jenkins Home

Jenkins configuration is stored in:

```text
/var/jenkins_home
```

The Docker volume contains information such as:

```text
jobs
pipeline configuration
plugins
users
credentials
build history
system configuration
Jenkins secrets
```

Because the volume is external, rebuilding the Jenkins image does not delete Jenkins configuration.

The lifecycle is therefore:

```text
Docker image
    |
    | replace/rebuild
    v
Jenkins container
    |
    | uses
    v
jenkins_home volume
    |
    +--> Jenkins configuration persists
```

---

# Important Security Warning

The `jenkins_home` volume must never be committed to Git or published.

It may contain:

* Jenkins credentials
* encrypted secrets
* GitHub or GitLab credentials
* AWS credential configuration
* pipeline configuration
* build history
* user information

Backups of `jenkins_home` must also remain private.

---

# Why Docker Socket Is Not Mounted

The controller intentionally does not mount:

```text
/var/run/docker.sock
```

The Terraform infrastructure pipeline does not require Jenkins to control the Docker daemon.

Avoiding the Docker socket reduces the privileges available to Jenkins.

A Docker socket mount effectively gives a container significant control over the host system and should only be provided when required.

---

# Build the Jenkins Controller

## Where to Run

Run these commands on the **DigitalOcean Jenkins server**.

Move to the repository:

```bash
cd ~/terraform-eks-multi-env-platform
```

Move into the controller directory:

```bash
cd jenkins-controller
```

Build the image:

```bash
docker compose build
```

Verify the image exists:

```bash
docker images
```

You should see:

```text
terraform-jenkins-controller
```

---

# Start Jenkins

Start Jenkins in detached mode:

```bash
docker compose up -d
```

Verify:

```bash
docker compose ps
```

The Jenkins container should eventually report a healthy status.

You can also check:

```bash
docker ps
```

---

# View Jenkins Logs

Run:

```bash
docker compose logs -f
```

To stop following the logs:

```text
Ctrl + C
```

This does not stop Jenkins.

---

# Verify Jenkins Locally

From the DigitalOcean server:

```bash
curl -I http://localhost:8080/login
```

A successful response should return an HTTP status such as:

```text
HTTP/1.1 200 OK
```

---

# Verify Installed Tooling

Enter the Jenkins container:

```bash
docker exec -it jenkins-terraform-controller bash
```

Then verify:

```bash
terraform version
```

```bash
aws --version
```

```bash
kubectl version --client
```

```bash
helm version --short
```

```bash
git --version
```

```bash
make --version
```

Exit:

```bash
exit
```

---

# Jenkins Pipeline Model

The repository uses a Jenkins Multibranch Pipeline.

The main workflow is:

```text
Git Push
   |
   v
Jenkins Multibranch Pipeline
   |
   v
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
AWS Identity Check
   |
   v
Terraform Init
   |
   v
Terraform Validate
   |
   +----------------------+
   |                      |
   | ACTION=plan          | ACTION=apply
   |                      |
   v                      v
Terraform Plan       Terraform Plan
                          |
                          v
                    Manual Approval
                          |
                          v
                    Terraform Apply
                          |
                          v
                    Infrastructure
                    Verification

ACTION=destroy
      |
      v
Destroy Plan
      |
      v
Manual Approval
      |
      v
Terraform Destroy
```

---

# Supported Environments

The pipeline supports:

```text
dev
test
staging
```

Each environment uses its own:

```text
backend/<environment>.hcl
```

and:

```text
environments/<environment>.tfvars
```

For example:

```text
backend/dev.hcl
environments/dev.tfvars
```

---

# Jenkins Credentials

The pipeline uses Jenkins Credentials rather than storing secrets in source control.

The configured credentials include:

```text
aws-access-key-id
aws-secret-access-key
mysql-root-password
mysql-app-password
```

The MySQL credentials are injected into Terraform as:

```text
TF_VAR_mysql_root_password
TF_VAR_mysql_password
```

The values must never appear in:

* Git commits
* Terraform variable files
* screenshots
* README files
* pipeline source code

---

# Git Repository Credentials

The Multibranch Pipeline connects to the Git repository using a Jenkins-managed GitHub credential.

Repository access credentials are stored in Jenkins rather than embedded in the repository URL or Jenkinsfile.

---

# AWS Authentication

For the bootcamp implementation, Jenkins uses AWS credentials stored in Jenkins Credentials.

For a production implementation, the preferred design would be:

```text
Jenkins
   |
   v
Dedicated CI identity
   |
   v
AWS IAM role
   |
   v
Short-lived credentials
```

Possible production approaches include:

* IAM role assumption
* workload identity
* OIDC federation
* another short-lived credential mechanism

Static long-lived AWS access keys should be avoided where possible.

---

# EKS Connectivity

The Jenkins server must be able to reach the EKS API endpoint.

The Jenkins public IP is therefore included in the Terraform variable:

```text
cluster_endpoint_public_access_cidrs
```

Access should be restricted to specific `/32` addresses.

For example:

```hcl
cluster_endpoint_public_access_cidrs = [
  "ADMIN_PUBLIC_IP/32",
  "JENKINS_PUBLIC_IP/32"
]
```

Do not permanently configure:

```text
0.0.0.0/0
```

for the EKS API endpoint.

---

# Jenkins Network Security

The Jenkins UI should not be exposed to the entire Internet.

For the lab environment, the DigitalOcean Cloud Firewall should restrict:

```text
TCP 22
TCP 8080
```

to trusted administrator IP addresses.

A stronger production design would use:

```text
Internet
   |
   v
HTTPS :443
   |
   v
Reverse Proxy
   |
   v
Jenkins :8080
```

with TLS enabled.

---

# Jenkins Health Check

Docker Compose performs a health check against:

```text
http://localhost:8080/login
```

This allows Docker to determine whether the Jenkins web application is responding.

View health status with:

```bash
docker compose ps
```

or:

```bash
docker inspect jenkins-terraform-controller
```

---

# Stop Jenkins

To stop the controller without deleting it:

```bash
docker compose stop
```

Start it again with:

```bash
docker compose start
```

---

# Restart Jenkins

Run:

```bash
docker compose restart
```

---

# Rebuild Jenkins After Dockerfile Changes

If the Dockerfile is modified:

```bash
docker compose build --no-cache
```

Then recreate the container:

```bash
docker compose up -d
```

Because `jenkins_home` is external, Jenkins configuration remains available.

---

# Remove the Jenkins Container

To remove the controller while keeping Jenkins data:

```bash
docker compose down
```

This removes the container and Compose network.

It does not delete the external:

```text
jenkins_home
```

volume.

---

# Do Not Delete Jenkins Data Accidentally

Do not run commands such as:

```bash
docker volume rm jenkins_home
```

unless Jenkins data is intentionally being permanently deleted.

Also avoid broad cleanup commands such as:

```bash
docker system prune --volumes
```

on a Jenkins server without first understanding what Docker volumes will be removed.

---

# Backup Jenkins Home

Before major controller changes or server teardown, stop Jenkins:

```bash
docker compose stop
```

Create a backup:

```bash
sudo mkdir -p /root/jenkins-backups
```

```bash
sudo docker run \
  --rm \
  -v jenkins_home:/source:ro \
  -v /root/jenkins-backups:/backup \
  alpine \
  tar czf \
  /backup/jenkins_home_backup.tar.gz \
  -C /source \
  .
```

Verify the archive:

```bash
sudo gzip -t \
  /root/jenkins-backups/jenkins_home_backup.tar.gz
```

List it:

```bash
sudo ls -lh /root/jenkins-backups/
```

The backup must be stored securely and must never be committed to the project repository.

---

# Disaster Recovery

The Jenkins controller can be recreated using:

```text
Git repository
      |
      v
jenkins-controller/Dockerfile
      |
      v
docker-compose.yml
      |
      v
Custom Jenkins Image
```

If the private `jenkins_home` backup is also available, Jenkins configuration can be restored.

This separates:

```text
Controller definition
        +
Persistent Jenkins configuration
```

from:

```text
Disposable compute server
```

---

# Terraform Pipeline Safety Controls

The Jenkins pipeline includes several controls to reduce infrastructure risk.

## Formatting

Terraform formatting is checked using:

```bash
terraform fmt -check -recursive
```

## Validation

Terraform configuration is validated before planning:

```bash
terraform validate
```

## Plan Before Apply

Infrastructure is always planned before an apply operation.

## Manual Apply Approval

Terraform does not automatically apply infrastructure after every Git change.

A human must explicitly approve the apply stage.

## Manual Destroy Approval

Destroy operations also require explicit manual approval.

## Saved Plans

The pipeline creates a Terraform plan and applies that exact plan.

This prevents infrastructure from changing between review and execution.

## Secret Scoping

AWS and MySQL credentials are injected only into pipeline stages that require them.

## No Terraform Plan Archiving

Binary Terraform plan files are not archived as Jenkins artifacts because plan files can contain sensitive information.

## Workspace Cleanup

Temporary Terraform plan files and Jenkins workspace data are cleaned after the pipeline completes.

---

# Infrastructure Verification

After a successful Terraform apply, Jenkins runs infrastructure verification.

The verification script checks:

```text
AWS identity
EKS cluster status
kubectl context
worker nodes
Fargate profile
EBS CSI add-on
EBS CSI pods
MySQL namespace
MySQL pods
PVCs
StorageClasses
MySQL services
```

This allows the pipeline to verify that infrastructure was not only provisioned but is operational.

---

# Infrastructure Destruction

The pipeline supports controlled infrastructure teardown.

The sequence is:

```text
Terraform Init
      |
      v
Terraform Validate
      |
      v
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

This provides an auditable infrastructure lifecycle rather than manually deleting AWS resources from the console.

---

# Controller Lifecycle

The complete controller lifecycle is:

```text
Repository
    |
    v
Clone to DigitalOcean
    |
    v
docker compose build
    |
    v
Custom Jenkins image
    |
    v
docker compose up -d
    |
    v
Jenkins Multibranch Pipeline
    |
    v
Terraform delivery
    |
    v
Infrastructure verification
    |
    v
Controlled infrastructure destroy
    |
    v
docker compose stop
    |
    v
DigitalOcean server teardown
```

---

# Production Improvements

This controller is suitable for a learning and portfolio environment, but additional controls would be recommended for production.

## Use Jenkins Agents

A production controller should normally coordinate builds rather than executing every Terraform operation directly on the controller.

A better architecture would be:

```text
Jenkins Controller
        |
        v
Ephemeral Jenkins Agent
        |
        v
Terraform
        |
        v
AWS
```

## Replace Static AWS Credentials

Use short-lived AWS authentication through:

* IAM roles
* OIDC
* workload identity
* role assumption

## HTTPS

Expose Jenkins through HTTPS rather than directly exposing port `8080`.

## Private Networking

Run Jenkins behind a private network, VPN, bastion, or zero-trust access layer.

## Infrastructure as Code for Jenkins Host

Provision the DigitalOcean Jenkins host using Terraform rather than creating the server manually.

## Automated Jenkins Configuration

Use Jenkins Configuration as Code to automate:

* global Jenkins settings
* credentials references
* security configuration
* plugins
* job definitions

## Centralized Logging

Send Jenkins logs to a centralized logging system.

## Backups

Automate encrypted Jenkins home backups and regularly test restoration.

---

# Troubleshooting

## Jenkins Container Does Not Start

Check:

```bash
docker compose ps
```

Then:

```bash
docker compose logs
```

---

## Jenkins Health Check Fails

Test:

```bash
curl -I http://localhost:8080/login
```

Check Jenkins logs:

```bash
docker compose logs -f
```

---

## Terraform Command Not Found

Enter the container:

```bash
docker exec -it jenkins-terraform-controller bash
```

Check:

```bash
terraform version
```

If Terraform is missing, rebuild the image:

```bash
docker compose build --no-cache
docker compose up -d
```

---

## Jenkins Cannot Access AWS

Verify credentials exist in Jenkins.

Then verify from the pipeline environment:

```bash
aws sts get-caller-identity
```

Do not publish the returned account ID or IAM ARN in screenshots.

---

## Jenkins Cannot Access EKS

Verify the Jenkins public IP is present in:

```text
cluster_endpoint_public_access_cidrs
```

Then test:

```bash
aws eks update-kubeconfig \
  --name YOUR_CLUSTER_NAME \
  --region ca-central-1
```

```bash
kubectl get nodes
```

---

## Terraform State Lock Error

Before force-unlocking Terraform state, verify:

* no Jenkins build is running
* no local Terraform operation is running
* no other engineer is modifying the same environment

Do not immediately use `terraform force-unlock`.

State locking exists to prevent concurrent modifications to infrastructure.

---

# Interview Explanation

A concise explanation of this implementation:

> “I containerized the Jenkins controller so the infrastructure delivery environment is reproducible and version-controlled. The image includes pinned versions of Terraform, AWS CLI, kubectl, Helm, Git, and Make. Jenkins uses a persistent external home volume so the controller image can be rebuilt without losing configuration. The Terraform pipeline performs format and validation checks, initializes environment-specific S3 remote state, generates plans, requires manual approval before apply or destroy, and verifies EKS, EBS CSI, MySQL, and PVC resources after deployment. Credentials are managed through Jenkins rather than committed to source control.”

---

# Key Design Decisions

| Decision                | Reason                                      |
| ----------------------- | ------------------------------------------- |
| Custom Jenkins image    | Reproducible tooling                        |
| Pinned tool versions    | Deterministic builds                        |
| Docker Compose          | Simple controller lifecycle                 |
| External Jenkins volume | Persistent configuration                    |
| No Docker socket        | Reduced host privilege                      |
| Jenkins Credentials     | Avoid secrets in Git                        |
| Multibranch Pipeline    | Branch-aware CI/CD                          |
| Manual apply approval   | Prevent uncontrolled infrastructure changes |
| Manual destroy approval | Protect against accidental teardown         |
| Saved Terraform plans   | Apply reviewed infrastructure changes       |
| Post-apply verification | Confirm infrastructure health               |
| S3 Terraform backend    | Shared authoritative remote state           |

---

# Summary

This Jenkins controller provides a reproducible infrastructure CI/CD environment for the Terraform EKS platform.

It demonstrates several important DevOps principles:

```text
Infrastructure as Code
Containerized tooling
Version-controlled CI/CD
Secret management
Remote Terraform state
Manual infrastructure approvals
Infrastructure validation
Operational verification
Controlled teardown
Reproducible environments
```

The Jenkins server itself is treated as disposable compute, while its controller definition remains permanently reproducible from this repository.
