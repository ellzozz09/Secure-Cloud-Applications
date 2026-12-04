# Project status audit — 4 December 2026

Basis: `main` at `08d2a3f` plus remote branches, read from a public clone.
**Not checked:** GitHub PR states, Actions run results, branch protection,
Environments, and anything in AWS. Terraform, Bandit, pip-audit, Gitleaks and a
Docker daemon were not available, so none of them ran in this audit.

| Area | Status | Problems | Required action (owner) |
|---|---|---|---|
| Application: worker | Partially completed | `process_task()` raises `NotImplementedError`, so every valid task fails | Implement task logic (M4) |
| Application: API | Partially completed (unmerged) | Code and tests only on `feat/m3-lambda-api`; no Lambda or API Gateway Terraform | Merge after fixes; add resources (M3) |
| AWS infrastructure | Partially completed / Missing | No ECR, ECS, Lambda, API Gateway, worker security group; WAF not associated; no X-Ray config | M3, M4, M1 |
| Terraform | Implemented, not verified | M3 branch adds `compute.tf` and `outputs.tf` at repo root, where Terraform ignores them | Move into `terraform/` (M3) |
| Docker | Implemented, not verified here | Root `Dockerfile`, plan expects `src/worker/Dockerfile`; copies all of `src/`; libzstd fix unmerged | Merge fix, agree path (M4) |
| CI/CD | Partially completed | No deploy or DAST workflow active; no `terraform plan` | M5 after dependencies |
| Security gates | Implemented, new changes not verified in CI | Previously passed empty scans; no image build check (fixed on this branch) | Review CI run (M5) |
| IAM | Partially completed | On `main`, ECS execution and worker roles have no permissions | Merge `feat/member1-ecs-worker-iam` (M1) |
| Secrets management | Implemented, not verified | Plan only; secret holds configuration, no rotation; AWS account ID is hardcoded in `config.tf` | M5/M1 |
| Compliance | Partially completed | M5 crosswalk is stale (still says local drafts); no live Config results | Update after merges (M5) |
| Testing | Partially completed | Only policy tests (10 passed) ran here; worker/API tests need boto3, moto | CI run |
| Documentation | Partially completed | Missing microservice architecture, backup/DR report, ECR scan report; API test report is blank; IAM matrix stale | M1–M4 |
| Final deliverables | Missing | Final report, lessons learned, presentation deck, screenshots | M5 with team |

The old "missing `aws_sqs_queue.tasks` / `aws_dynamodb_table.tasks`" error:
both resources are now defined in `terraform/data.tf`. `terraform validate`
still needs a CI run to confirm.

## Verification levels

| Level | Result |
|---|---|
| Local | Pipeline policy tests: 10 passed; an unpinned action was correctly rejected. Trial merges of the three open branches onto `main`: no conflicts |
| CI | Not run for this branch |
| AWS deployment / runtime | None verified |

## Findings to raise with teammates

1. **M3:** move `compute.tf` and `outputs.tf` into `terraform/` and merge their
   contents with the existing `outputs.tf`. The new CI layout gate fails until then.
2. **M2:** `network.tf` creates one private NACL rule per S3/DynamoDB CIDR in each
   direction. The default quota is 20 rules per direction (maximum 40), so apply
   may fail. Count the rules in a plan.
   Source: https://docs.aws.amazon.com/AmazonVPC/latest/UserGuide/VPC_Appendix_Limits.html
3. **M2:** gateway endpoints are attached only to the private route table, but the
   plan runs ECS in public subnets. Add the public route table.
4. **M1:** `backend.tf` hardcodes `profile = "depi-team-3"`, which a GitHub runner
   will not have; this must change before CI can run `terraform plan`.
5. **M1:** the OIDC role has state access only, not the read permissions a plan needs.
6. **M4:** worker logic is the main functional blocker.

## Order of work

1. M1 merges ECS IAM; M4 merges libzstd fix; M3 fixes paths and merges.
2. M3/M4 add Lambda, API Gateway, ECR, ECS; M4 implements `process_task()`.
3. M1 applies (cost approval first).
4. M5 activates deployment, adds DAST, collects evidence, finishes final report.
