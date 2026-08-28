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

        stage('Checkout') {
            steps {
                checkout scm

                sh '''
                    set -euo pipefail

                    echo "Current Git branch:"
                    git branch --show-current || true

                    echo "Commit:"
                    git rev-parse --short HEAD

                    echo "Repository status:"
                    git status --short
                '''
            }
        }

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

                    if (!allowedEnvironments.contains(params.ENVIRONMENT)) {
                        error(
                            "Unsupported environment: ${params.ENVIRONMENT}"
                        )
                    }

                    if (!allowedActions.contains(params.ACTION)) {
                        error(
                            "Unsupported action: ${params.ACTION}"
                        )
                    }
                }

                sh '''
                    set -euo pipefail

                    test -f "backend/${ENVIRONMENT}.hcl"
                    test -f "environments/${ENVIRONMENT}.tfvars"

                    echo "Environment: ${ENVIRONMENT}"
                    echo "Action: ${ACTION}"
                    echo "Backend: backend/${ENVIRONMENT}.hcl"
                    echo "Variables: environments/${ENVIRONMENT}.tfvars"
                '''
            }
        }

        stage('Tooling Check') {
            steps {
                sh '''
                    set -euo pipefail

                    echo "== Git =="
                    git --version

                    echo "== Terraform =="
                    terraform version

                    echo "== AWS CLI =="
                    aws --version

                    echo "== kubectl =="
                    kubectl version --client

                    echo "== Helm =="
                    helm version --short
                '''
            }
        }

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

                        aws sts get-caller-identity \
                          --query '{Account:Account,Arn:Arn}' \
                          --output table
                    '''
                }
            }
        }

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

                        terraform init \
                          -reconfigure \
                          -backend-config="backend/${ENVIRONMENT}.hcl"
                    '''
                }
            }
        }

        stage('Terraform Validate') {
            steps {
                sh '''
                    set -euo pipefail

                    terraform validate
                '''
            }
        }

        stage('Terraform Plan') {
            when {
                expression {
                    params.ACTION == 'plan' ||
                    params.ACTION == 'apply'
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

                        terraform plan \
                          -var-file="environments/${ENVIRONMENT}.tfvars" \
                          -out="${ENVIRONMENT}.tfplan"
                    '''
                }
            }
        }

        stage('Apply Approval') {
            when {
                expression {
                    params.ACTION == 'apply'
                }
            }

            steps {
                script {
                    input(
                        message:
                            "Apply Terraform plan to ${params.ENVIRONMENT}?",
                        ok: 'Apply Infrastructure'
                    )
                }
            }
        }

        stage('Terraform Apply') {
            when {
                expression {
                    params.ACTION == 'apply'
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

                        terraform apply \
                          -auto-approve \
                          "${ENVIRONMENT}.tfplan"
                    '''
                }
            }
        }

        stage('Verify Infrastructure') {
            when {
                expression {
                    params.ACTION == 'apply'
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

                        echo "Verifying cluster:"
                        echo "${CLUSTER_NAME}"
                        echo "Region: ${REGION}"

                        aws eks update-kubeconfig \
                          --name "${CLUSTER_NAME}" \
                          --region "${REGION}"

                        ./scripts/verify.sh \
                          "${ENVIRONMENT}" \
                          "${REGION}"
                    '''
                }
            }
        }

        stage('Destroy Plan') {
            when {
                expression {
                    params.ACTION == 'destroy'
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

                        terraform plan \
                          -destroy \
                          -var-file="environments/${ENVIRONMENT}.tfvars" \
                          -out="${ENVIRONMENT}-destroy.tfplan"
                    '''
                }
            }
        }

        stage('Destroy Approval') {
            when {
                expression {
                    params.ACTION == 'destroy'
                }
            }

            steps {
                script {
                    input(
                        message:
                            "DESTROY the ${params.ENVIRONMENT} environment? This operation removes infrastructure.",
                        ok: 'Destroy Infrastructure'
                    )
                }
            }
        }

        stage('Terraform Destroy') {
            when {
                expression {
                    params.ACTION == 'destroy'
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

                        terraform apply \
                          -auto-approve \
                          "${ENVIRONMENT}-destroy.tfplan"
                    '''
                }
            }
        }
    }

    post {
        always {
            sh '''
                rm -f ./*.tfplan || true
            '''

            deleteDir()
        }

        success {
            echo 'Terraform pipeline completed successfully.'
        }

        failure {
            echo 'Terraform pipeline failed. Review the console output before retrying.'
        }

        aborted {
            echo 'Terraform pipeline was aborted.'
        }
    }
}