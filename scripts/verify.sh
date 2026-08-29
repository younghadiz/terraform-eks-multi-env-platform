#!/usr/bin/env bash

set -euo pipefail


ENVIRONMENT="${1:-dev}"
REGION="${2:-ca-central-1}"

PROJECT_NAME="terraform-eks-multi-env-platform"
CLUSTER_NAME="${PROJECT_NAME}-${ENVIRONMENT}"


echo
echo "========================================"
echo " Terraform EKS Verification"
echo "========================================"
echo
echo "Environment : ${ENVIRONMENT}"
echo "Region      : ${REGION}"
echo "Cluster     : ${CLUSTER_NAME}"
echo


echo "== AWS caller identity =="

aws sts get-caller-identity \
  --query '{Account:Account,Arn:Arn}' \
  --output table


echo
echo "== EKS cluster status =="

CLUSTER_STATUS="$(
  aws eks describe-cluster \
    --name "${CLUSTER_NAME}" \
    --region "${REGION}" \
    --query 'cluster.status' \
    --output text
)"

echo "${CLUSTER_STATUS}"

if [[ "${CLUSTER_STATUS}" != "ACTIVE" ]]; then
  echo "ERROR: EKS cluster is not ACTIVE."
  exit 1
fi


echo
echo "== Configure kubeconfig =="

aws eks update-kubeconfig \
  --name "${CLUSTER_NAME}" \
  --region "${REGION}"


echo
echo "== Kubernetes context =="

kubectl config current-context


echo
echo "== Worker nodes =="

kubectl get nodes \
  -o wide


echo
echo "== Fargate profiles =="

aws eks list-fargate-profiles \
  --cluster-name "${CLUSTER_NAME}" \
  --region "${REGION}"


echo
echo "== EBS CSI add-on =="

EBS_CSI_STATUS="$(
  aws eks describe-addon \
    --cluster-name "${CLUSTER_NAME}" \
    --addon-name aws-ebs-csi-driver \
    --region "${REGION}" \
    --query 'addon.status' \
    --output text
)"

echo "${EBS_CSI_STATUS}"

if [[ "${EBS_CSI_STATUS}" != "ACTIVE" ]]; then
  echo "ERROR: EBS CSI add-on is not ACTIVE."
  exit 1
fi


echo
echo "== EBS CSI pods =="

kubectl get pods \
  -n kube-system \
  -o wide \
  | grep ebs-csi || true


echo
echo "== MySQL namespace =="

kubectl get namespace mysql


echo
echo "== MySQL pods =="

kubectl get pods \
  -n mysql \
  -o wide


echo
echo "== MySQL PVCs =="

kubectl get pvc \
  -n mysql


echo
echo "== Storage classes =="

kubectl get storageclass


echo
echo "== MySQL services =="

kubectl get services \
  -n mysql


echo
echo "========================================"
echo " Verification completed successfully"
echo "========================================"