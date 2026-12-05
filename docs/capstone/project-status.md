# Project status — 6 December 2026

Levels: **I** implemented, **L** locally tested, **CI** passed in GitHub Actions,
**D** deployed, **S** live security tested. **Nothing is D or S.**

CI evidence: the PR #21 review reports all five jobs passing before the review
corrections. Later commits need their own run. PR #21 is not merged.

| Requirement | Owner | Level | Pending |
|---|---|---|---|
| Network, DynamoDB, SQS, secret, backup | M2 | I on `main`, CI (validate) | NACL quota, endpoint routes, restore drill |
| IAM roles | M1 | I (partial) | ECS role policies on an unmerged branch |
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

The project is undeployed by team decision for this sprint.
