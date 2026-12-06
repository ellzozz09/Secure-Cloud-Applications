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
| ECR, ECS, worker security group | M4 | PR #16 open, not on `main` | See the issues above |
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

**Worker infrastructure:** this PR no longer defines ECR/ECS resources. They belong to
M4's PR #16 (`terraform/worker.tf`), which is not merged, so there is no ECR repository,
ECS cluster, service or worker security group on `main`.

**Issues to fix in PR #16 before it merges (M4):**
- The ECR repository is named `depi-dev-worker`, but M1's ECS execution policy only
  allows image pulls from `repository/depi/background-worker`, so tasks could not pull
  the image. The name must match (the plan also specifies `depi/background-worker`).
- The repository is `MUTABLE` and the task definition uses the tag `dev`; the team asked
  for immutable tags with unique tags (the disabled deployment workflow tags with the
  commit SHA).

The project is undeployed by team decision for this sprint.
