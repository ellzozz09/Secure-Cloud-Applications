# Project status — 6 December 2026

Levels: **I** implemented, **L** locally tested, **CI** passed in GitHub Actions,
**D** deployed, **S** live security tested. **Nothing is D or S.**

CI evidence: GitHub Actions run `47692707673` on commit `3616658`, 5/5 jobs passed (Gitleaks, Python security
scans, Python unit tests, Terraform format and validation, worker image build and
hardening). This is automated CI validation only. It does not show that anything
was deployed or that any AWS integration works. Commits added after `3616658`
need their own run. PR #21 is not merged.

Still **pending** (not performed): Terraform deployment, live API testing, live AWS
Config evaluation, end-to-end execution (API to SQS to worker to DynamoDB).

| Requirement | Owner | Level | Pending |
|---|---|---|---|
| Network, DynamoDB, SQS, secret, backup | M2 | I on `main`, CI (validate) | NACL quota, endpoint routes, restore drill |
| IAM roles | M1 | I on `main` (PR #14 merged); policy simulation 38/38 evaluations, policy documents only | Deployed-role and live validation |
| WAF, AWS Config | M1 | I | Live evaluation |
| Cognito, API code, validation | M3 | I on `main` (PR #20), CI | Live tests |
| API Gateway, authorizer, logs, throttling | M3 (drafted by M5) | I on PR #21, CI (validate) | M3 review |
| Alarms | M2 (drafted by M5) | I on PR #21, CI (validate) | M2 review |
| ECR, ECS, worker security group | M4 (drafted by M5) | I on PR #21, CI (validate) | M4 review |
| Worker task logic | M4 | **Not on `main`:** `process_task()` raises `NotImplementedError` | Implementation and stricter validation are on the unmerged M4 branch |
| Worker Docker image | M4 | I on `main`, CI (build, non-root, read-only import) | `libzstd1` upgrade is on the unmerged M4 branch; ECR scan |
| CI security gates, policy tests | M5 | I on PR #21, CI | Rerun after corrections; merge |
| pytest import and AWS isolation fix | M5 | L, merged (PR #19) | |
| Deployment workflow | M5 | Draft, disabled | Not planned this sprint |
| OWASP ZAP DAST | M5 | Not implemented | Needs a deployed API |
| Cosign signing | M4/M5 | In disabled draft only | Deployment |
| Scan reports | M5 | Old worker snapshot only | Summaries from CI runs |
| Backup/DR report, ECR scan report | M2, M4 | Missing | Deployment |
| Final report | M5 | Draft | Evidence, team input |
| Lessons learned, slides, rehearsal | All | Missing | Later updates |

**Integration conflict to resolve before merging both:** M4's PR #16 adds
`terraform/worker.tf`, and this PR's `terraform/ecs.tf` defines the same resource
addresses (`aws_ecr_repository.worker`, `aws_security_group.worker`,
`aws_ecs_task_definition.worker`, `aws_ecs_service.worker`). Whichever merges second
fails `terraform validate` with duplicate resources. M4 and the team leader must
decide which file stays. M4's version also uses a mutable ECR repository and the
image tag `dev`; the team asked for immutable tags (see the deployment guide).

The project is undeployed by team decision for this sprint.
