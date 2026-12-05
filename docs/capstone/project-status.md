# Project status — 5 December 2026

Levels: **I** implemented, **L** locally tested, **CI** passed in GitHub Actions,
**D** deployed, **S** live security tested. Nothing is D or S.

| Requirement | Owner | Level | Pending |
|---|---|---|---|
| Network, DynamoDB, SQS, secret, backup | M2 | I | NACL quota, endpoint routes, restore drill |
| IAM roles | M1 | I (partial) | ECS role policies on unmerged branch |
| WAF, AWS Config | M1 | I | Live evaluation |
| Cognito, API code, validation | M3 | I, merged (PR #20) | Live tests |
| API Gateway, authorizer, logs, throttling, alarms | M3 (drafted by M5) | I on this branch | M3 review, validate |
| ECR, ECS, worker security group | M4 (drafted by M5) | I on this branch | M4 review, validate |
| Worker task logic and message validation | M4 | I on M4 branch | Merge |
| CI security gates, policy tests | M5 | I; 14 policy/contract tests L | CI run |
| pytest import and AWS isolation fix | M5 | L (12/12), merged (PR #19) | |
| Deployment workflow | M5 | Draft, disabled | Resources, role, `m5-deploy` environment |
| OWASP ZAP DAST | M5 | Not implemented | Deployed API and test user |
| Cosign signing | M4/M5 | In disabled draft only | Deployment |
| Scan reports | M5 | Old worker snapshot only | CI results |
| Backup/DR report, ECR scan report | M2, M4 | Missing | Deployment |
| Final report | M5 | Draft | Evidence, team input |
| Lessons learned, slides | All | Missing | |

Not ready for submission: no CI run of this branch and no deployment.
