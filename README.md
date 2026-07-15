# AWS Multi-Region Disaster Recovery Architecture

Automated (or single-trigger) failover from a primary AWS region to a DR region with near-zero data loss and minimal downtime.

## Architecture

```
                     ┌────────────────────┐
   Route 53 ────────▶│  US-EAST-1 (Primary)│
   (Failover Routing) │  ALB → ASG → RDS    │
                     └─────────┬──────────┘
                               │ Cross-Region Replication
                               ▼
                     ┌────────────────────┐
                     │  US-WEST-2 (DR)     │
                     │  ALB → ASG(0-1)→RDS │
                     └────────────────────┘
                               ▲
        CloudWatch ──▶ Lambda (failover) ──▶ SNS (on-call alert)
```

- **Primary Region:** `us-east-1` — Load Balancer → Application Tier (ASG/EKS) → Primary DB
- **DR Region:** `us-west-2` — Standby environment, scaled to 0–1 until failover
- **Replication:** RDS Cross-Region Read Replica (or native DB replication) + S3 CRR + EBS snapshot copy
- **Orchestration:** Route 53 health checks → CloudWatch alarms → Lambda failover function → SNS notification
- **IaC:** Terraform, parameterized per region, remote state in S3 + DynamoDB lock table

## Repo Structure

```
terraform/
  modules/          # reusable modules: vpc, alb, app-tier, database
  environments/
    primary/        # us-east-1 root module
    dr/             # us-west-2 root module
lambda/
  failover/         # Lambda failover function source
docs/
  runbook.md        # failover + failback runbook
  dr-drill-checklist.md
.github/workflows/  # CI: terraform fmt/validate/plan
```

## Prerequisites

- Terraform >= 1.6
- AWS CLI configured with a profile that has access to both regions
- An S3 bucket + DynamoDB table for remote state (create once, see `terraform/environments/primary/backend.tf`)

## Quick Start

```bash
# 1. Bootstrap remote state (one-time, per account)
aws s3 mb s3://<your-tfstate-bucket> --region us-east-1
aws dynamodb create-table \
  --table-name terraform-locks \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region us-east-1

# 2. Deploy primary region
cd terraform/environments/primary
terraform init
terraform apply

# 3. Deploy DR region
cd ../dr
terraform init
terraform apply
```

## Failover

See [`docs/runbook.md`](docs/runbook.md) for the full detect → trigger → scale → DNS-cutover → resume sequence, and the one-click fail-back procedure.

## Status

- [x] Terraform module skeletons (vpc, alb, app-tier, database)
- [x] Lambda failover function skeleton
- [ ] Cross-region replication wiring (RDS read replica promotion logic)
- [ ] Route 53 health check + failover routing policy
- [ ] CI pipeline (`terraform plan` on PR)
- [ ] First DR drill executed
