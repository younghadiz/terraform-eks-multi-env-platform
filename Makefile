SHELL := /bin/bash

ENV ?= dev

TFVARS := environments/$(ENV).tfvars
BACKEND := backend/$(ENV).hcl

PLAN := $(ENV).tfplan
DESTROY_PLAN := $(ENV)-destroy.tfplan


.PHONY: \
	fmt \
	fmt-check \
	init \
	validate \
	plan \
	show-plan \
	apply \
	destroy-plan \
	show-destroy-plan \
	destroy-apply \
	kubeconfig \
	verify \
	clean


fmt:
	terraform fmt -recursive


fmt-check:
	terraform fmt -check -recursive -diff


init:
	terraform init \
		-reconfigure \
		-backend-config="$(BACKEND)"


validate:
	terraform validate


plan:
	terraform plan \
		-var-file="$(TFVARS)" \
		-out="$(PLAN)"


show-plan:
	terraform show "$(PLAN)"


apply:
	terraform apply "$(PLAN)"


destroy-plan:
	terraform plan \
		-destroy \
		-var-file="$(TFVARS)" \
		-out="$(DESTROY_PLAN)"


show-destroy-plan:
	terraform show "$(DESTROY_PLAN)"


destroy-apply:
	terraform apply "$(DESTROY_PLAN)"


kubeconfig:
	@REGION=$$(awk -F'"' \
		'/^[[:space:]]*region[[:space:]]*=/{print $$2}' \
		"$(TFVARS)"); \
	aws eks update-kubeconfig \
		--name "terraform-eks-multi-env-platform-$(ENV)" \
		--region "$$REGION"


verify:
	@REGION=$$(awk -F'"' \
		'/^[[:space:]]*region[[:space:]]*=/{print $$2}' \
		"$(TFVARS)"); \
	./scripts/verify.sh "$(ENV)" "$$REGION"


clean:
	rm -f \
		"$(PLAN)" \
		"$(DESTROY_PLAN)"