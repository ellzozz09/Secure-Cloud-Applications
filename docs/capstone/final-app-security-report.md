# Final application security report (draft)

## Scope
Cloud-native background task manager on AWS (us-east-1), DEPI Project 5, Team 3.

## Architecture
See `../architecture/microservice-architecture.md`.

## Controls in the repository
| Area | Control | Source |
|---|---|---|
| Identity | Cognito groups (RBAC), department attribute (ABAC), 30-minute tokens | `terraform/compute.tf`, `src/api/validators.py` |
| Input | Allow-list validation, size limit, unknown fields rejected | `src/api/validators.py` |
| Edge | WAF managed rules and rate limit, API throttling | `terraform/waf.tf`, `terraform/api.tf` |
| Access | Separate roles per workload; OIDC for GitHub | `terraform/security.tf` |
| Data | Encryption, point-in-time recovery, backups, DLQ | `terraform/data.tf` |
| Container | Pinned base image, UID 10001, read-only rootfs, no capabilities | `Dockerfile`, `terraform/ecs.tf` |
| Pipeline | Gitleaks, Bandit, pip-audit, pytest, Terraform checks, image check | `.github/workflows/ci-security.yml` |
| Detection | Access logs, alarms, incident playbook | `terraform/monitoring.tf`, `../security/app-incident-response-playbook.md` |

## Testing evidence
- Worker unit tests: 12 passed locally (Python 3.14, 4 December 2026).
- CI on PR #21: the review reports all five jobs passing (before the review corrections).
- Live API security tests and DAST: not run; the application is not deployed.

## Current limitations
The worker does not process tasks yet: `process_task()` in `src/worker/worker.py`
raises `NotImplementedError`. An implementation is on M4's unmerged branch.

## Residual risks
Public-subnet worker tasks; no secret rotation; no Terraform plan in CI; no IaC or
container vulnerability scan in CI; worker tracing not delivered.

## Compliance
Controls are mapped in `../compliance/compliance-control-matrix.md`. This is an
engineering crosswalk, not a certification or compliance claim.

## Contributions
M1 IAM, WAF, Config, threat model. M2 network and data. M3 API and identity.
M4 worker and container. M5 pipeline, security gates and documentation.
