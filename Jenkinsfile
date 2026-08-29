pipeline {
    agent any

    options {
        timestamps()

        disableConcurrentBuilds()

        skipDefaultCheckout(true)

        buildDiscarder(
            logRotator(
                numToKeepStr: '20',
                artifactNumToKeepStr: '5'
            )
        )

        timeout(
            time: 90,
            unit: 'MINUTES'
        )
    }

    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: [
                'dev',
                'test',
                'staging'
            ],
            description: 'Terraform environment to manage.'
        )

        choice(
            name: 'ACTION',
            choices: [
                'plan',
                'apply',
                'destroy'
            ],
            description: 'Terraform infrastructure action.'
        )
    }

    environment {
        TF_IN_AUTOMATION = 'true'
        TF_INPUT         = 'false'

        AWS_REGION         = 'ca-central-1'
        AWS_DEFAULT_REGION = 'ca-central-1'
    }

    stages {

        /*
         * ---------------------------------------------------------
         * Checkout
         * ---------------------------------------------------------
         *
         * Explicitly check out the SCM revision discovered by the
         * Jenkins Multibranch Pipeline.
         *
         * Jenkins may check out a commit in detached-HEAD state,
         * so git branch --show-current can legitimately be empty.
         */
        stage('Checkout') {
            steps {
                checkout scm

                sh '''
                    set -euo pipefail

                    echo "========================================"
                    echo "Git Checkout Information"
                    echo "========================================"

                    echo "Branch / SCM head:"
                    echo "${BRANCH_NAME:-detached-head}"

                    echo
                    echo "Current Git branch:"
                    git branch --show-current || true

                    echo
                    echo "Commit:"
                    git rev-parse --short HEAD

                    echo
                    echo "Commit message:"
                    git log -1 --pretty=%s

                    echo
                    echo "Repository status:"
                    git status --short

                    echo "========================================"
                '''
            }
        }

        /*
         * ---------------------------------------------------------
         * Resolve and Validate Parameters
         * ---------------------------------------------------------
         *
         * A newly discovered Multibranch Pipeline can run before
         * Jenkins has fully populated build parameters.
         *
         * Therefore:
         *
         *   ENVIRONMENT defaults to dev
         *   ACTION defaults to plan
         *
         * This ensures an automatic branch-indexing build can never
         * accidentally default to apply or destroy.
         */
        stage('Validate Parameters') {
            steps {
                script {
                    def allowedEnvironments = [
                        'dev',
                        'test',
                        'staging'
                    ]

                    def allowedActions = [
                        'plan',
                        'apply',
                        'destroy'
                    ]

                    /*
                     * Resolve Jenkins parameters into dedicated
                     * runtime environment variables.
                     *
                     * Safe Multibranch defaults:
                     *
                     * TARGET_ENVIRONMENT = dev
                     * TERRAFORM_ACTION   = plan
                     */
                    env.TARGET_ENVIRONMENT =
                        params.ENVIRONMENT?.trim() ?: 'dev'

                    env.TERRAFORM_ACTION =
                        params.ACTION?.trim() ?: 'plan'

                    if (
                        !allowedEnvironments.contains(
                            env.TARGET_ENVIRONMENT
                        )
                    ) {
                        error(
                            "Unsupported environment: " +
                            "${env.TARGET_ENVIRONMENT}. " +
                            "Allowed values: " +
                            "${allowedEnvironments.join(', ')}"
                        )
                    }

                    if (
                        !allowedActions.contains(
                            env.TERRAFORM_ACTION
                        )
                    ) {
                        error(
                            "Unsupported action: " +
                            "${env.TERRAFORM_ACTION}. " +
                            "Allowed values: " +
                            "${allowedActions.join(', ')}"
                        )
                    }
                }

                sh '''
                    set -euo pipefail

                    BACKEND_FILE="backend/${TARGET_ENVIRONMENT}.hcl"
                    TFVARS_FILE="environments/${TARGET_ENVIRONMENT}.tfvars"

                    echo "========================================"
                    echo "Terraform Pipeline Parameters"
                    echo "========================================"
                    echo "Environment : ${TARGET_ENVIRONMENT}"
                    echo "Action      : ${TERRAFORM_ACTION}"
                    echo "Backend     : ${BACKEND_FILE}"
                    echo "Variables   : ${TFVARS_FILE}"
                    echo "========================================"

                    echo
                    echo "Checking required environment files..."

                    if [ ! -f "${BACKEND_FILE}" ]; then
                        echo "ERROR: Missing backend configuration:"
                        echo "${BACKEND_FILE}"
                        exit 1
                    fi

                    if [ ! -f "${TFVARS_FILE}" ]; then
                        echo "ERROR: Missing Terraform variables file:"
                        echo "${TFVARS_FILE}"
                        exit 1
                    fi

                    echo
                    echo "Required environment files exist."
                '''
            }
        }

        /*
         * ---------------------------------------------------------
         * Tooling Check
         * ---------------------------------------------------------
         *
         * Verify the custom Jenkins controller contains all tools
         * required by this Terraform delivery pipeline.
         */
        stage('Tooling Check') {
            steps {
                sh '''
                    set -euo pipefail

                    echo "========================================"
                    echo "Jenkins Terraform Toolchain"
                    echo "========================================"

                    echo
                    echo "== Git =="
                    git --version

                    echo
                    echo "== Terraform =="
                    terraform version

                    echo
                    echo "== AWS CLI =="
                    aws --version

                    echo
                    echo "== kubectl =="
                    kubectl version --client

                    echo
                    echo "== Helm =="
                    helm version --short

                    echo
                    echo "== Make =="
                    make --version | head -1

                    echo
                    echo "========================================"
                '''
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Format Check
         * ---------------------------------------------------------
         *
         * CI does not rewrite Terraform files.
         *
         * It fails if committed Terraform code is not formatted.
         */
        stage('Format Check') {
            steps {
                sh '''
                    set -euo pipefail

                    terraform fmt \
                      -check \
                      -recursive \
                      -diff
                '''
            }
        }

        /*
         * ---------------------------------------------------------
         * AWS Identity Check
         * ---------------------------------------------------------
         *
         * Confirm Jenkins can authenticate to AWS before Terraform
         * attempts backend or infrastructure operations.
         *
         * AWS credentials are scoped only to this stage.
         */
        stage('AWS Identity Check') {
            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        echo "========================================"
                        echo "AWS Identity Check"
                        echo "========================================"

                        aws sts get-caller-identity \
                          --query '{Account:Account,Arn:Arn}' \
                          --output table

                        echo "========================================"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Init
         * ---------------------------------------------------------
         *
         * Reconfigure Terraform to use the environment-specific
         * S3 backend.
         *
         * Examples:
         *
         * backend/dev.hcl
         * backend/test.hcl
         * backend/staging.hcl
         */
        stage('Terraform Init') {
            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        echo "Initializing Terraform backend:"
                        echo "backend/${TARGET_ENVIRONMENT}.hcl"

                        terraform init \
                          -reconfigure \
                          -backend-config="backend/${TARGET_ENVIRONMENT}.hcl"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Validate
         * ---------------------------------------------------------
         */
        stage('Terraform Validate') {
            steps {
                sh '''
                    set -euo pipefail

                    terraform validate
                '''
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Plan
         * ---------------------------------------------------------
         *
         * A normal plan is generated for:
         *
         *   ACTION=plan
         *   ACTION=apply
         *
         * Apply always consumes this exact saved plan.
         *
         * The plan file is never archived because Terraform plan
         * files can contain sensitive information.
         */
        stage('Terraform Plan') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'plan' ||
                    env.TERRAFORM_ACTION == 'apply'
                }
            }

            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    ),
                    string(
                        credentialsId: 'mysql-root-password',
                        variable: 'TF_VAR_mysql_root_password'
                    ),
                    string(
                        credentialsId: 'mysql-app-password',
                        variable: 'TF_VAR_mysql_password'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        PLAN_FILE="${TARGET_ENVIRONMENT}.tfplan"

                        echo "========================================"
                        echo "Terraform Plan"
                        echo "========================================"
                        echo "Environment: ${TARGET_ENVIRONMENT}"
                        echo "Plan file:   ${PLAN_FILE}"
                        echo "========================================"

                        terraform plan \
                          -var-file="environments/${TARGET_ENVIRONMENT}.tfvars" \
                          -out="${PLAN_FILE}"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Manual Apply Approval
         * ---------------------------------------------------------
         *
         * Infrastructure cannot be changed by ACTION=apply without
         * explicit human approval.
         */
        stage('Apply Approval') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'apply'
                }
            }

            steps {
                script {
                    input(
                        message:
                            "Apply the saved Terraform plan to " +
                            "${env.TARGET_ENVIRONMENT}?",
                        ok: 'Apply Infrastructure'
                    )
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Apply
         * ---------------------------------------------------------
         *
         * Apply the exact binary plan produced previously.
         *
         * Terraform is not allowed to generate a new plan after
         * approval.
         */
        stage('Terraform Apply') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'apply'
                }
            }

            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    ),
                    string(
                        credentialsId: 'mysql-root-password',
                        variable: 'TF_VAR_mysql_root_password'
                    ),
                    string(
                        credentialsId: 'mysql-app-password',
                        variable: 'TF_VAR_mysql_password'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        PLAN_FILE="${TARGET_ENVIRONMENT}.tfplan"

                        if [ ! -f "${PLAN_FILE}" ]; then
                            echo "ERROR: Saved Terraform plan not found:"
                            echo "${PLAN_FILE}"
                            exit 1
                        fi

                        terraform apply \
                          -auto-approve \
                          "${PLAN_FILE}"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Post-Apply Infrastructure Verification
         * ---------------------------------------------------------
         *
         * Verify:
         *
         * - EKS cluster
         * - EC2 worker nodes
         * - Fargate profile
         * - EBS CSI add-on
         * - EBS CSI pods
         * - MySQL pods
         * - PersistentVolumeClaims
         * - StorageClasses
         * - MySQL services
         */
        stage('Verify Infrastructure') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'apply'
                }
            }

            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        REGION="$(
                          terraform output -raw region
                        )"

                        CLUSTER_NAME="$(
                          terraform output -raw cluster_name
                        )"

                        echo "========================================"
                        echo "Infrastructure Verification"
                        echo "========================================"
                        echo "Environment : ${TARGET_ENVIRONMENT}"
                        echo "Cluster     : ${CLUSTER_NAME}"
                        echo "Region      : ${REGION}"
                        echo "========================================"

                        aws eks update-kubeconfig \
                          --name "${CLUSTER_NAME}" \
                          --region "${REGION}"

                        if [ ! -x "./scripts/verify.sh" ]; then
                            echo "ERROR: scripts/verify.sh is missing"
                            echo "or is not executable."
                            exit 1
                        fi

                        ./scripts/verify.sh \
                          "${TARGET_ENVIRONMENT}" \
                          "${REGION}"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Destroy Plan
         * ---------------------------------------------------------
         *
         * Destruction follows the same plan-then-approval pattern.
         *
         * The exact saved destroy plan must be approved before it
         * can be applied.
         */
        stage('Destroy Plan') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'destroy'
                }
            }

            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    ),
                    string(
                        credentialsId: 'mysql-root-password',
                        variable: 'TF_VAR_mysql_root_password'
                    ),
                    string(
                        credentialsId: 'mysql-app-password',
                        variable: 'TF_VAR_mysql_password'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        DESTROY_PLAN_FILE="${TARGET_ENVIRONMENT}-destroy.tfplan"

                        echo "========================================"
                        echo "Terraform Destroy Plan"
                        echo "========================================"
                        echo "Environment: ${TARGET_ENVIRONMENT}"
                        echo "Plan file:   ${DESTROY_PLAN_FILE}"
                        echo "========================================"

                        terraform plan \
                          -destroy \
                          -var-file="environments/${TARGET_ENVIRONMENT}.tfvars" \
                          -out="${DESTROY_PLAN_FILE}"
                    '''
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Manual Destroy Approval
         * ---------------------------------------------------------
         */
        stage('Destroy Approval') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'destroy'
                }
            }

            steps {
                script {
                    input(
                        message:
                            "DESTROY the " +
                            "${env.TARGET_ENVIRONMENT} " +
                            "environment? This operation removes " +
                            "infrastructure.",
                        ok: 'Destroy Infrastructure'
                    )
                }
            }
        }

        /*
         * ---------------------------------------------------------
         * Terraform Destroy
         * ---------------------------------------------------------
         *
         * Apply the exact destroy plan approved by the operator.
         */
        stage('Terraform Destroy') {
            when {
                expression {
                    env.TERRAFORM_ACTION == 'destroy'
                }
            }

            steps {
                withCredentials([
                    string(
                        credentialsId: 'aws-access-key-id',
                        variable: 'AWS_ACCESS_KEY_ID'
                    ),
                    string(
                        credentialsId: 'aws-secret-access-key',
                        variable: 'AWS_SECRET_ACCESS_KEY'
                    ),
                    string(
                        credentialsId: 'mysql-root-password',
                        variable: 'TF_VAR_mysql_root_password'
                    ),
                    string(
                        credentialsId: 'mysql-app-password',
                        variable: 'TF_VAR_mysql_password'
                    )
                ]) {
                    sh '''
                        set -euo pipefail

                        DESTROY_PLAN_FILE="${TARGET_ENVIRONMENT}-destroy.tfplan"

                        if [ ! -f "${DESTROY_PLAN_FILE}" ]; then
                            echo "ERROR: Saved destroy plan not found:"
                            echo "${DESTROY_PLAN_FILE}"
                            exit 1
                        fi

                        terraform apply \
                          -auto-approve \
                          "${DESTROY_PLAN_FILE}"
                    '''
                }
            }
        }
    }

    /*
     * -------------------------------------------------------------
     * Post Actions
     * -------------------------------------------------------------
     *
     * Terraform binary plans are deliberately deleted and never
     * archived because they can contain sensitive infrastructure
     * values.
     */
    post {
        always {
            sh '''
                rm -f ./*.tfplan || true
            '''

            deleteDir()
        }

        success {
            echo(
                'Terraform pipeline completed successfully.'
            )
        }

        failure {
            echo(
                'Terraform pipeline failed. ' +
                'Review the console output before retrying.'
            )
        }

        aborted {
            echo(
                'Terraform pipeline was aborted.'
            )
        }
    }
}