# Terraform Platform

Production-ready Terraform platform with best practices for multi-cloud, multi-tenant infrastructure management.

## Features

- **Multi-Cloud Support**: Designed for AWS, GCP, and Azure (AWS primary)
- **Blue/Green Deployments**: Zero-downtime deployment pattern built-in
- **Remote State Management**: S3 backend with native locking (no DynamoDB needed!)
- **Reusable Modules**: DRY principle with shared, tested modules
- **CI/CD Ready**: GitHub Actions workflows for plan, apply, and drift detection
- **Drift Detection**: Automated monitoring for infrastructure drift
- **Safe Defaults**: Explicit environment selection, no implicit workspaces
- **Multi-Tenant**: Scalable architecture for multiple tenants
- **Team-Friendly**: Standardized workflows with Makefile
- **Well-Documented**: Comprehensive guides and examples

## Quick Start

### Prerequisites

- **Terraform** >= 1.6
- **AWS CLI** configured with credentials
- **make** (for standardized workflows)
- **jq** (for JSON parsing in scripts)

### 1. Bootstrap Backend

First, create the S3 bucket for remote state:

```bash
# Default: us-east-1, default profile
./scripts/bootstrap/bootstrap-backend.sh

# Custom region and profile
./scripts/bootstrap/bootstrap-backend.sh \
  --region ap-southeast-1 \
  --profile production \
  --project-name myproject

# Dry run to preview
./scripts/bootstrap/bootstrap-backend.sh --dry-run
```

This creates:
- S3 bucket with versioning and encryption
- Lifecycle policy (90-day retention)
- Secure bucket policies (HTTPS only)
- Backend configuration files

### 2. Initialize a Stack

```bash
# Using Makefile (recommended)
make init STACK=shared/global

# Or manually
cd stacks/shared/global
terraform init -backend-config=../../../.terraform-backend/backend-config.tfvars
```

### 3. Deploy Infrastructure

```bash
# Plan changes
make plan STACK=shared/global

# Apply changes (with approval prompt)
make apply STACK=shared/global

# Auto-approve (use with caution!)
make apply STACK=shared/global AUTO_APPROVE=true
```

### 4. Check for Drift

```bash
# Single stack
make drift-detect STACK=shared/global

# All stacks
make drift-detect-all
```

## Directory Structure

```
terraform-platform/
├── README.md                          # This file
├── Makefile                           # Standardized workflows
├── .terraform-backend/                # Backend configuration (created by bootstrap)
│   ├── backend-config.tfvars         # Shared S3 backend config
│   ├── backend.tf.template           # Template for stacks
│   └── examples/                     # Example backend configurations
│
├── modules/                          # Reusable building blocks
│   ├── network/aws/                  # VPC, subnets, routing
│   ├── compute/aws/
│   │   └── ecs-blue-green/          # ECS with blue/green support
│   ├── database/aws/                 # RDS, etc.
│   └── security/aws/                 # Security groups, IAM roles
│
├── stacks/                           # Root modules (terraform runs here)
│   ├── shared/
│   │   └── global/                   # Shared resources (S3, KMS, etc.)
│   │       ├── main.tf              ✅ Apply here
│   │       ├── backend.tf
│   │       ├── providers.tf
│   │       └── variables.tf
│   │
│   └── tenants/
│       └── tenant-a/
│           ├── prod/
│           │   ├── blue/             # Blue deployment
│           │   │   ├── main.tf      ✅ Apply here
│           │   │   ├── backend.tf
│           │   │   └── ...
│           │   └── green/            # Green deployment
│           │       └── ...
│           └── staging/
│               ├── blue/
│               └── green/
│
├── .github/workflows/                # CI/CD automation
│   ├── terraform-plan.yml           # PR reviews
│   ├── terraform-apply.yml          # Auto-deploy on merge
│   ├── drift-detection.yml          # Scheduled drift checks
│   └── blue-green-promote.yml       # Deployment promotion
│
└── scripts/
    ├── bootstrap/                    # Setup scripts
    │   └── bootstrap-backend.sh
    ├── drift-detection/              # Drift detection tools
    │   └── drift-detect-all.sh
    └── helpers/                      # Helper utilities
        └── blue-green-promote.sh
```

## Architecture Principles

### 1. Explicit Environment Selection

**NO implicit workspaces**. Each environment is a separate directory with its own state file:

```
❌ BAD: terraform workspace select prod
✅ GOOD: cd stacks/tenants/tenant-a/prod/blue
```

**Benefits:**
- Clear separation of environments
- No accidental deployments to wrong environment
- Easy to review in version control
- Better for team collaboration

### 2. State File Naming Convention

State files follow a hierarchical naming scheme:

```
shared/global/terraform.tfstate
tenants/<tenant>/<env>/<deployment>/terraform.tfstate
```

Examples:
- `shared/global/terraform.tfstate`
- `tenants/tenant-a/prod/blue/terraform.tfstate`
- `tenants/tenant-a/staging/blue/terraform.tfstate`

### 3. Blue/Green Deployment Pattern

Each tenant/environment has **two deployment slots**: blue and green.

**Workflow:**
1. Deploy new version to inactive slot (e.g., green)
2. Test green deployment
3. Promote green to active (traffic cutover)
4. Keep blue for instant rollback
5. Eventually, deploy next version to blue

**Benefits:**
- Zero-downtime deployments
- Instant rollback capability
- Side-by-side testing
- Safer production changes

### 4. Module Reusability

Modules are **generic** and **reusable** across tenants:

```hcl
module "vpc" {
  source = "../../../../../modules/network/aws"

  name_prefix = "${var.project_name}-${var.tenant_name}-${var.environment}"
  vpc_cidr    = var.vpc_cidr
  # ...
}
```

## Makefile Commands

The Makefile provides standardized workflows for the team:

### Bootstrap & Setup

```bash
make bootstrap                    # Setup S3 backend
make bootstrap-dry-run            # Preview bootstrap actions
make check-env                    # Verify environment configuration
```

### Terraform Operations

```bash
make init STACK=<stack>           # Initialize Terraform
make fmt                          # Format all .tf files
make fmt-check                    # Check formatting (CI mode)
make validate STACK=<stack>       # Validate configuration
make plan STACK=<stack>           # Create execution plan
make apply STACK=<stack>          # Apply changes
make destroy STACK=<stack>        # Destroy infrastructure (careful!)
make output STACK=<stack>         # Show outputs
make refresh STACK=<stack>        # Refresh state
```

### Drift Detection

```bash
make drift-detect STACK=<stack>   # Check single stack for drift
make drift-detect-all             # Check all stacks
```

### Blue/Green Deployment

```bash
make promote TENANT=<tenant> ENV=<env>    # Guided promotion
```

### Maintenance

```bash
make clean STACK=<stack>          # Clean Terraform cache
make clean-all                    # Clean all stacks
make upgrade STACK=<stack>        # Upgrade provider versions
make list-stacks                  # Show all available stacks
```

### CI/CD Helpers

```bash
make ci-init STACK=<stack>        # Non-interactive init
make ci-plan STACK=<stack>        # Plan with format checks
make ci-apply STACK=<stack>       # Apply with saved plan
```

### Examples

```bash
# Initialize shared stack
make init STACK=shared/global

# Plan changes for tenant-a production blue
make plan STACK=tenants/tenant-a/prod/blue

# Apply changes (with confirmation)
make apply STACK=tenants/tenant-a/prod/blue

# Check drift on production
make drift-detect STACK=tenants/tenant-a/prod/blue

# Promote from blue to green
make promote TENANT=tenant-a ENV=prod
```

## CI/CD Workflows

### GitHub Actions

The platform includes production-ready GitHub Actions workflows:

#### 1. Terraform Plan (PR Reviews)

**Trigger:** Pull requests to main/develop
**File:** `.github/workflows/terraform-plan.yml`

**Actions:**
- Detects changed stacks automatically
- Runs `terraform fmt`, `validate`, and `plan`
- Comments plan output on PR
- Prevents merging if plan fails

#### 2. Terraform Apply (Auto-Deploy)

**Trigger:** Push to main branch or manual dispatch
**File:** `.github/workflows/terraform-apply.yml`

**Actions:**
- Detects changed stacks from commit
- Runs plan and apply sequentially
- Requires approval for production
- Prevents concurrent applies (max-parallel: 1)

#### 3. Drift Detection (Scheduled)

**Trigger:** Daily at 2 AM UTC (cron: `0 2 * * *`)
**File:** `.github/workflows/drift-detection.yml`

**Actions:**
- Checks all stacks for drift
- Creates GitHub issue if drift detected
- Updates existing issues with new drift
- Sends notifications (optional)

#### 4. Blue/Green Promotion (Manual)

**Trigger:** Manual workflow dispatch
**File:** `.github/workflows/blue-green-promote.yml`

**Actions:**
- Validates target deployment health
- Deploys to target (if requested)
- Requires approval for traffic cutover
- Monitors promotion
- Provides rollback guidance

### Setup CI/CD

1. **Configure AWS Credentials:**

   ```bash
   # Option 1: OIDC (Recommended)
   # Create IAM role with trust policy for GitHub OIDC
   # Set secret: AWS_ROLE_TO_ASSUME

   # Option 2: Access Keys (Not recommended for production)
   # Set secrets: AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY
   ```

2. **Set Repository Variables:**

   ```bash
   # In GitHub repo settings > Secrets and variables > Actions
   TERRAFORM_APPROVERS=user1,user2,user3  # Comma-separated GitHub usernames
   ```

3. **Enable Workflows:**

   Push code to repository. Workflows will trigger automatically.

## Best Practices

### Security

1. **Never commit secrets** to version control
   - Use AWS Secrets Manager or Parameter Store
   - Reference secrets in container definitions
   - Use sensitive variables for passwords

2. **Use HTTPS-only policies**
   - S3 bucket policies enforce HTTPS
   - ALB redirects HTTP to HTTPS

3. **Enable encryption**
   - S3 state bucket: AES256 encryption
   - RDS: Storage encryption with KMS
   - ECS: Encrypt container environment variables

4. **Principle of least privilege**
   - IAM roles with minimal permissions
   - Security groups with specific rules

### State Management

1. **Never edit state manually**
   ```bash
   ❌ terraform state rm ...  # Don't do this without understanding!
   ✅ terraform import ...     # Import existing resources
   ```

2. **Use state locking**
   - S3 native locking is automatic
   - If lock gets stuck: `terraform force-unlock LOCK_ID`

3. **Review state before apply**
   ```bash
   make plan STACK=<stack>    # Always plan first
   make apply STACK=<stack>   # Then apply
   ```

### Module Development

1. **Keep modules generic**
   - No hardcoded values
   - All configuration via variables
   - Use sensible defaults

2. **Document variables**
   ```hcl
   variable "example" {
     description = "Clear description of purpose"
     type        = string
     default     = "sensible-default"

     validation {
       condition     = length(var.example) > 0
       error_message = "Example cannot be empty"
     }
   }
   ```

3. **Output useful values**
   ```hcl
   output "example_id" {
     description = "ID of the example resource"
     value       = aws_example.main.id
   }
   ```

### Naming Conventions

1. **Resources:**
   ```
   ${project}-${tenant}-${environment}-${resource}
   terraform-platform-tenant-a-prod-vpc
   ```

2. **Tags:**
   ```hcl
   tags = {
     Project     = "terraform-platform"
     Tenant      = "tenant-a"
     Environment = "prod"
     Deployment  = "blue"
     ManagedBy   = "Terraform"
   }
   ```

3. **State files:**
   ```
   tenants/<tenant>/<env>/<deployment>/terraform.tfstate
   ```

### Team Collaboration

1. **Use Makefile** for consistent workflows
   ```bash
   make plan STACK=...     # Not: cd ... && terraform plan
   ```

2. **Always run fmt** before committing
   ```bash
   make fmt                # Format all files
   ```

3. **Write descriptive commit messages**
   ```
   feat(tenant-a): add RDS instance for production

   - Added PostgreSQL 15.4 instance
   - Multi-AZ enabled
   - Performance Insights enabled
   ```

4. **Review plans carefully**
   - Check resource counts
   - Verify no unexpected deletions
   - Understand all changes

## Troubleshooting

### Error: Backend not initialized

```bash
Error: Backend initialization required

Solution:
make init STACK=<stack>
```

### Error: State locked

```bash
Error: Error acquiring the state lock

Solution:
# Wait for other operation to complete, or:
cd stacks/<stack>
terraform force-unlock LOCK_ID
```

### Error: Plan file not found

```bash
Error: No plan file found

Solution:
make plan STACK=<stack>   # Create plan first
make apply STACK=<stack>  # Then apply
```

### Drift detected

```bash
Solution:
1. Review what changed:
   make plan STACK=<stack>

2. Decide on action:
   a) Apply Terraform to revert changes
   b) Import changes into Terraform state

3. Fix:
   make apply STACK=<stack>
```

### Provider version conflicts

```bash
Error: version constraint ... doesn't match

Solution:
make upgrade STACK=<stack>   # Upgrade providers
make init STACK=<stack>      # Re-initialize
```

## Onboarding Guide

### For New Team Members

1. **Setup local environment:**
   ```bash
   # Install prerequisites
   brew install terraform awscli jq make

   # Clone repository
   git clone <repo-url>
   cd terraform-platform

   # Check environment
   make check-env
   ```

2. **Configure AWS credentials:**
   ```bash
   aws configure --profile default
   # Or use SSO:
   aws configure sso --profile production
   ```

3. **Initialize a test stack:**
   ```bash
   # Start with shared/global (safest)
   make init STACK=shared/global
   make plan STACK=shared/global
   ```

4. **Read documentation:**
   - This README
   - `.terraform-backend/README.md`
   - Module READMEs (if available)

5. **Practice workflow:**
   ```bash
   # Format code
   make fmt

   # Validate
   make validate STACK=shared/global

   # Plan (read-only)
   make plan STACK=shared/global
   ```

### For New Tenants

1. **Create tenant directory structure:**
   ```bash
   TENANT=tenant-b

   mkdir -p stacks/tenants/${TENANT}/prod/{blue,green}
   mkdir -p stacks/tenants/${TENANT}/staging/{blue,green}
   ```

2. **Copy configuration from existing tenant:**
   ```bash
   cp -r stacks/tenants/tenant-a/prod/blue/* \
         stacks/tenants/${TENANT}/prod/blue/
   ```

3. **Update configuration:**
   - Edit `backend.tf`: Change state key
   - Edit `providers.tf`: Update tags
   - Edit `variables.tf`: Set tenant-specific defaults
   - Edit `main.tf`: Configure resources

4. **Deploy:**
   ```bash
   make init STACK=tenants/${TENANT}/prod/blue
   make plan STACK=tenants/${TENANT}/prod/blue
   make apply STACK=tenants/${TENANT}/prod/blue
   ```

## Support

- **Documentation:** This README and inline code comments
- **Issues:** Use GitHub Issues for bugs and feature requests
- **Discussions:** Use GitHub Discussions for questions

## Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/amazing-feature`
3. Make changes and test thoroughly
4. Run fmt: `make fmt`
5. Commit changes: `git commit -m 'feat: add amazing feature'`
6. Push to branch: `git push origin feature/amazing-feature`
7. Open a Pull Request

## License

[Your License Here]

## Acknowledgments

Built with best practices from:
- [Terraform Best Practices](https://www.terraform-best-practices.com/)
- [AWS Well-Architected Framework](https://aws.amazon.com/architecture/well-architected/)
- Gruntwork's [Terragrunt](https://terragrunt.gruntwork.io/)
- HashiCorp's [Terraform Cloud](https://www.terraform.io/cloud)

---

**Made with ❤️ by DevOps Team**
