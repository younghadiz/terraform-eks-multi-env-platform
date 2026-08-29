FROM jenkins/jenkins:2.568.2-jdk21

USER root

ARG TERRAFORM_VERSION=1.16.0
ARG KUBECTL_VERSION=v1.35.6
ARG HELM_VERSION=v3.21.0

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
      bash \
      ca-certificates \
      curl \
      git \
      gnupg \
      jq \
      make \
      openssh-client \
      unzip && \
    rm -rf /var/lib/apt/lists/*

# ---------------------------------------------------------
# Terraform
# ---------------------------------------------------------

RUN curl -fsSLo \
      "/tmp/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
      "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" && \
    curl -fsSLo \
      /tmp/terraform_SHA256SUMS \
      "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_SHA256SUMS" && \
    cd /tmp && \
    grep \
      "terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
      terraform_SHA256SUMS \
      | sha256sum -c - && \
    unzip \
      "/tmp/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
      -d /usr/local/bin && \
    rm -f \
      "/tmp/terraform_${TERRAFORM_VERSION}_linux_amd64.zip" \
      /tmp/terraform_SHA256SUMS && \
    terraform version

# AWS CLI v2
RUN curl -fsSLo /tmp/awscliv2.zip \
      "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" && \
    unzip -q \
      /tmp/awscliv2.zip \
      -d /tmp && \
    /tmp/aws/install && \
    rm -rf \
      /tmp/aws \
      /tmp/awscliv2.zip && \
    aws --version

# kubectl
RUN curl -fsSLo /usr/local/bin/kubectl \
      "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" && \
    curl -fsSLo /tmp/kubectl.sha256 \
      "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl.sha256" && \
    echo "$(cat /tmp/kubectl.sha256)  /usr/local/bin/kubectl" \
      | sha256sum -c - && \
    chmod +x /usr/local/bin/kubectl && \
    rm -f /tmp/kubectl.sha256 && \
    kubectl version --client

# ---------------------------------------------------------
# Helm
# ---------------------------------------------------------

RUN curl -fsSLo \
      "/tmp/helm-${HELM_VERSION}-linux-amd64.tar.gz" \
      "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz" && \
    curl -fsSLo \
      /tmp/helm.sha256 \
      "https://get.helm.sh/helm-${HELM_VERSION}-linux-amd64.tar.gz.sha256sum" && \
    cd /tmp && \
    sha256sum -c helm.sha256 && \
    tar -xzf \
      "/tmp/helm-${HELM_VERSION}-linux-amd64.tar.gz" \
      -C /tmp && \
    mv \
      /tmp/linux-amd64/helm \
      /usr/local/bin/helm && \
    rm -rf \
      /tmp/linux-amd64 \
      "/tmp/helm-${HELM_VERSION}-linux-amd64.tar.gz" \
      /tmp/helm.sha256 && \
    helm version --short

USER jenkins

RUN jenkins-plugin-cli --plugins \
    workflow-aggregator \
    workflow-multibranch \
    git \
    credentials-binding \
    ssh-agent \
    pipeline-stage-view