# Terraform Platform Makefile
# Standardized workflow for team collaboration with best practices built-in
#
# Usage:
#   make init STACK=shared/global
#   make plan STACK=tenants/tenant-a/prod/blue
#   make apply STACK=tenants/tenant-a/prod/blue
#   make promote TENANT=tenant-a ENV=prod
#
# Safety features:
#   - Explicit environment selection (no implicit workspaces)
#   - Automatic fmt and validate before plan
#   - Plan file required for apply
#   - Drift detection automation
#   - Blue/green promotion support

.DEFAULT_GOAL := help
SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c

# Colors for output
RED    := \033[0;31m
GREEN  := \033[0;32m
YELLOW := \033[1;33m
BLUE   := \033[0;34m
NC     := \033[0m # No Color

# Configuration
PROJECT_ROOT := $(shell pwd)
BACKEND_CONFIG := $(PROJECT_ROOT)/.terraform-backend/backend-config.tfvars
STACKS_DIR := $(PROJECT_ROOT)/stacks

# Required parameters
STACK ?=
TENANT ?=
ENV ?=
DEPLOYMENT ?=

# Optional parameters
AWS_PROFILE ?= default
AWS_REGION ?= us-east-1
PROJECT_NAME ?= terraform-platform
TF_VERSION ?= latest
AUTO_APPROVE ?= false

# Derived paths
ifdef STACK
	STACK_DIR := $(STACKS_DIR)/$(STACK)
	PLAN_FILE := $(STACK_DIR)/tfplan.$(shell date +%Y%m%d-%H%M%S)
	LATEST_PLAN := $(STACK_DIR)/tfplan.latest
endif

# Terraform flags
TF_FLAGS := -no-color
TF_INIT_FLAGS := -backend-config=$(BACKEND_CONFIG)
TF_PLAN_FLAGS := -detailed-exitcode -out=$(LATEST_PLAN)
TF_APPLY_FLAGS :=

# Add auto-approve if requested (not recommended for production)
ifeq ($(AUTO_APPROVE),true)
	TF_APPLY_FLAGS += -auto-approve
endif

##@ Bootstrap & Setup

.PHONY: bootstrap
bootstrap: ## Bootstrap Terraform backend (S3 bucket setup)
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Bootstrapping Terraform Backend$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@./scripts/bootstrap/bootstrap-backend.sh \
		--region $(AWS_REGION) \
		--profile $(AWS_PROFILE) \
		--project-name $(PROJECT_NAME)

.PHONY: bootstrap-dry-run
bootstrap-dry-run: ## Dry run bootstrap (show what would be created)
	@./scripts/bootstrap/bootstrap-backend.sh \
		--region $(AWS_REGION) \
		--profile $(AWS_PROFILE) \
		--project-name $(PROJECT_NAME) \
		--dry-run

##@ Terraform Operations

.PHONY: init
init: check-stack check-backend ## Initialize Terraform (required before other operations)
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Initializing Stack: $(STACK)$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@cd $(STACK_DIR) && terraform init $(TF_INIT_FLAGS) $(TF_FLAGS)
	@echo -e "$(GREEN)✓ Initialization complete$(NC)"

.PHONY: fmt
fmt: ## Format all Terraform files
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Formatting Terraform Files$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@terraform fmt -recursive $(PROJECT_ROOT)
	@echo -e "$(GREEN)✓ Formatting complete$(NC)"

.PHONY: fmt-check
fmt-check: ## Check if files are formatted (CI mode)
	@echo -e "$(BLUE)Checking Terraform format...$(NC)"
	@if ! terraform fmt -recursive -check $(PROJECT_ROOT); then \
		echo -e "$(RED)✗ Format check failed. Run 'make fmt' to fix.$(NC)"; \
		exit 1; \
	fi
	@echo -e "$(GREEN)✓ All files are properly formatted$(NC)"

.PHONY: validate
validate: check-stack ## Validate Terraform configuration
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Validating Stack: $(STACK)$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@cd $(STACK_DIR) && terraform validate $(TF_FLAGS)
	@echo -e "$(GREEN)✓ Validation successful$(NC)"

.PHONY: plan
plan: check-stack fmt validate ## Create execution plan (always runs fmt + validate first)
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Planning Stack: $(STACK)$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@cd $(STACK_DIR) && terraform plan $(TF_PLAN_FLAGS) $(TF_FLAGS) || EXIT_CODE=$$?; \
	if [ $$EXIT_CODE -eq 2 ]; then \
		echo -e "$(YELLOW)⚠ Changes detected$(NC)"; \
		echo -e "$(YELLOW)Plan saved to: $(LATEST_PLAN)$(NC)"; \
		echo -e "$(YELLOW)Apply changes: make apply STACK=$(STACK)$(NC)"; \
	elif [ $$EXIT_CODE -eq 0 ]; then \
		echo -e "$(GREEN)✓ No changes needed$(NC)"; \
		rm -f $(LATEST_PLAN); \
	else \
		echo -e "$(RED)✗ Plan failed$(NC)"; \
		exit $$EXIT_CODE; \
	fi

.PHONY: plan-destroy
plan-destroy: check-stack ## Create destroy plan
	@echo -e "$(YELLOW)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(YELLOW)Planning DESTROY for Stack: $(STACK)$(NC)"
	@echo -e "$(YELLOW)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@cd $(STACK_DIR) && terraform plan -destroy $(TF_PLAN_FLAGS) $(TF_FLAGS)
	@echo -e "$(YELLOW)⚠ Destroy plan saved to: $(LATEST_PLAN)$(NC)"

.PHONY: apply
apply: check-stack check-plan-exists ## Apply changes (requires plan file)
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Applying Stack: $(STACK)$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(YELLOW)Plan file: $(LATEST_PLAN)$(NC)"
	@if [ "$(AUTO_APPROVE)" != "true" ]; then \
		echo -e "$(YELLOW)⚠ This will apply changes to your infrastructure$(NC)"; \
		read -p "Continue? (yes/no): " CONFIRM; \
		if [ "$$CONFIRM" != "yes" ]; then \
			echo -e "$(RED)Apply cancelled$(NC)"; \
			exit 1; \
		fi; \
	fi
	@cd $(STACK_DIR) && terraform apply $(LATEST_PLAN)
	@rm -f $(LATEST_PLAN)
	@echo -e "$(GREEN)✓ Apply complete$(NC)"

.PHONY: destroy
destroy: check-stack ## Destroy infrastructure (requires confirmation)
	@echo -e "$(RED)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(RED)DESTROYING Stack: $(STACK)$(NC)"
	@echo -e "$(RED)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(RED)⚠ WARNING: This will destroy all resources in this stack!$(NC)"
	@read -p "Type the stack name to confirm: " CONFIRM; \
	if [ "$$CONFIRM" != "$(STACK)" ]; then \
		echo -e "$(RED)Confirmation failed. Destroy cancelled.$(NC)"; \
		exit 1; \
	fi
	@cd $(STACK_DIR) && terraform destroy $(TF_FLAGS)
	@echo -e "$(GREEN)✓ Destroy complete$(NC)"

.PHONY: output
output: check-stack ## Show stack outputs
	@cd $(STACK_DIR) && terraform output

.PHONY: refresh
refresh: check-stack ## Refresh state to match real infrastructure
	@echo -e "$(BLUE)Refreshing state for: $(STACK)$(NC)"
	@cd $(STACK_DIR) && terraform apply -refresh-only -auto-approve $(TF_FLAGS)

.PHONY: show
show: check-stack ## Show current state
	@cd $(STACK_DIR) && terraform show

##@ Blue/Green Deployment

.PHONY: promote
promote: check-promote-params ## Promote blue to green or vice versa
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Blue/Green Promotion$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@./scripts/helpers/blue-green-promote.sh \
		--tenant $(TENANT) \
		--env $(ENV) \
		--profile $(AWS_PROFILE)

##@ Drift Detection

.PHONY: drift-detect
drift-detect: check-stack ## Detect infrastructure drift
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Drift Detection: $(STACK)$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@cd $(STACK_DIR) && terraform plan -detailed-exitcode $(TF_FLAGS) > /dev/null; \
	EXIT_CODE=$$?; \
	if [ $$EXIT_CODE -eq 2 ]; then \
		echo -e "$(YELLOW)⚠ DRIFT DETECTED$(NC)"; \
		echo -e "$(YELLOW)Infrastructure has drifted from state$(NC)"; \
		echo -e "$(YELLOW)Run 'make plan STACK=$(STACK)' to see details$(NC)"; \
		exit 2; \
	elif [ $$EXIT_CODE -eq 0 ]; then \
		echo -e "$(GREEN)✓ No drift detected$(NC)"; \
	else \
		echo -e "$(RED)✗ Drift detection failed$(NC)"; \
		exit $$EXIT_CODE; \
	fi

.PHONY: drift-detect-all
drift-detect-all: ## Detect drift across all stacks
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Drift Detection: All Stacks$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@./scripts/drift-detection/drift-detect-all.sh

##@ Maintenance

.PHONY: clean
clean: check-stack ## Clean Terraform files (cache, plan files)
	@echo -e "$(YELLOW)Cleaning Terraform files for: $(STACK)$(NC)"
	@cd $(STACK_DIR) && rm -rf .terraform .terraform.lock.hcl tfplan.*
	@echo -e "$(GREEN)✓ Cleaned$(NC)"

.PHONY: clean-all
clean-all: ## Clean all stacks
	@echo -e "$(YELLOW)Cleaning all Terraform files...$(NC)"
	@find $(STACKS_DIR) -type d -name ".terraform" -exec rm -rf {} + 2>/dev/null || true
	@find $(STACKS_DIR) -type f -name ".terraform.lock.hcl" -delete 2>/dev/null || true
	@find $(STACKS_DIR) -type f -name "tfplan.*" -delete 2>/dev/null || true
	@echo -e "$(GREEN)✓ All stacks cleaned$(NC)"

.PHONY: upgrade
upgrade: check-stack ## Upgrade provider versions
	@echo -e "$(BLUE)Upgrading providers for: $(STACK)$(NC)"
	@cd $(STACK_DIR) && terraform init -upgrade $(TF_INIT_FLAGS) $(TF_FLAGS)

##@ CI/CD Helpers

.PHONY: ci-init
ci-init: check-stack ## Initialize for CI/CD (non-interactive)
	@cd $(STACK_DIR) && terraform init -input=false $(TF_INIT_FLAGS) $(TF_FLAGS)

.PHONY: ci-plan
ci-plan: check-stack fmt-check validate ## Plan for CI/CD (with checks)
	@cd $(STACK_DIR) && terraform plan -input=false -detailed-exitcode $(TF_PLAN_FLAGS) $(TF_FLAGS)

.PHONY: ci-apply
ci-apply: check-stack check-plan-exists ## Apply for CI/CD (auto-approve with plan)
	@cd $(STACK_DIR) && terraform apply -input=false $(LATEST_PLAN)

##@ Information

.PHONY: list-stacks
list-stacks: ## List all available stacks
	@echo -e "$(BLUE)Available Stacks:$(NC)"
	@find $(STACKS_DIR) -name "*.tf" -type f | \
		xargs dirname | \
		sort -u | \
		sed "s|$(STACKS_DIR)/||" | \
		sed 's/^/  - /'

.PHONY: version
version: ## Show Terraform version
	@terraform version

.PHONY: check-env
check-env: ## Check environment configuration
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo -e "$(BLUE)Environment Configuration$(NC)"
	@echo -e "$(BLUE)━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━$(NC)"
	@echo "Project Root:    $(PROJECT_ROOT)"
	@echo "Backend Config:  $(BACKEND_CONFIG)"
	@echo "AWS Profile:     $(AWS_PROFILE)"
	@echo "AWS Region:      $(AWS_REGION)"
	@echo "Project Name:    $(PROJECT_NAME)"
	@echo ""
	@echo "Terraform Version:"
	@terraform version
	@echo ""
	@if [ -f "$(BACKEND_CONFIG)" ]; then \
		echo -e "$(GREEN)✓ Backend config exists$(NC)"; \
	else \
		echo -e "$(YELLOW)⚠ Backend config not found. Run 'make bootstrap' first.$(NC)"; \
	fi

##@ Validation & Safety

.PHONY: check-stack
check-stack:
ifndef STACK
	@echo -e "$(RED)Error: STACK parameter is required$(NC)"
	@echo -e "$(YELLOW)Usage: make <target> STACK=<stack-path>$(NC)"
	@echo -e "$(YELLOW)Example: make plan STACK=shared/global$(NC)"
	@echo -e "$(YELLOW)List stacks: make list-stacks$(NC)"
	@exit 1
endif
	@if [ ! -d "$(STACK_DIR)" ]; then \
		echo -e "$(RED)Error: Stack directory not found: $(STACK_DIR)$(NC)"; \
		exit 1; \
	fi

.PHONY: check-backend
check-backend:
	@if [ ! -f "$(BACKEND_CONFIG)" ]; then \
		echo -e "$(RED)Error: Backend config not found$(NC)"; \
		echo -e "$(YELLOW)Run 'make bootstrap' to create backend infrastructure$(NC)"; \
		exit 1; \
	fi

.PHONY: check-plan-exists
check-plan-exists:
	@if [ ! -f "$(LATEST_PLAN)" ]; then \
		echo -e "$(RED)Error: No plan file found$(NC)"; \
		echo -e "$(YELLOW)Run 'make plan STACK=$(STACK)' first$(NC)"; \
		exit 1; \
	fi

.PHONY: check-promote-params
check-promote-params:
ifndef TENANT
	@echo -e "$(RED)Error: TENANT parameter is required$(NC)"
	@echo -e "$(YELLOW)Usage: make promote TENANT=<tenant-name> ENV=<environment>$(NC)"
	@exit 1
endif
ifndef ENV
	@echo -e "$(RED)Error: ENV parameter is required$(NC)"
	@echo -e "$(YELLOW)Usage: make promote TENANT=<tenant-name> ENV=<environment>$(NC)"
	@exit 1
endif

##@ Help

.PHONY: help
help: ## Display this help message
	@awk 'BEGIN {FS = ":.*##"; printf "\n$(BLUE)Terraform Platform Makefile$(NC)\n\n$(YELLOW)Usage:$(NC)\n  make $(CYAN)<target>$(NC) STACK=$(CYAN)<stack-path>$(NC)\n"} /^[a-zA-Z_-]+:.*?##/ { printf "  $(CYAN)%-20s$(NC) %s\n", $$1, $$2 } /^##@/ { printf "\n$(YELLOW)%s$(NC)\n", substr($$0, 5) } ' $(MAKEFILE_LIST)
	@echo ""
	@echo -e "$(YELLOW)Examples:$(NC)"
	@echo -e "  $(CYAN)make bootstrap$(NC)                           # Setup backend infrastructure"
	@echo -e "  $(CYAN)make init STACK=shared/global$(NC)            # Initialize a stack"
	@echo -e "  $(CYAN)make plan STACK=shared/global$(NC)            # Create execution plan"
	@echo -e "  $(CYAN)make apply STACK=shared/global$(NC)           # Apply changes"
	@echo -e "  $(CYAN)make drift-detect STACK=shared/global$(NC)    # Check for drift"
	@echo -e "  $(CYAN)make promote TENANT=tenant-a ENV=prod$(NC)    # Blue/green promotion"
	@echo ""
	@echo -e "$(YELLOW)Safety Features:$(NC)"
	@echo "  • Explicit STACK parameter (no implicit workspaces)"
	@echo "  • Auto fmt + validate before plan"
	@echo "  • Plan file required for apply"
	@echo "  • Confirmation prompts for destructive actions"
	@echo "  • Drift detection automation"
	@echo ""
	@echo -e "$(YELLOW)Documentation:$(NC)"
	@echo "  README.md - Full documentation"
	@echo "  .terraform-backend/README.md - Backend setup guide"
	@echo ""

# Prevent make from deleting intermediate files
.PRECIOUS: $(LATEST_PLAN)

# Ensure make fails if any command in a pipeline fails
.POSIX:
