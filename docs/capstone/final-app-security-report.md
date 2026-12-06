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
| Container | Pinned base image, UID 10001, read-only rootfs, no capabilities | `Dockerfile`; worker ECS Terraform is in M4's PR #16 (`terraform/worker.tf`), not yet merged |
| Pipeline | Gitleaks, Bandit, pip-audit, pytest, Terraform checks, image check | `.github/workflows/ci-security.yml` |
| Detection | Access logs, alarms, incident playbook | `terraform/monitoring.tf`, `../security/app-incident-response-playbook.md` |

## Testing evidence
- Worker unit tests: 12 passed locally (Python 3.14, 4 December 2026).
- CI: GitHub Actions run `47692707673` on commit `3616658`, 5/5 jobs passed. This is automated validation (static
  checks, unit tests, Terraform format/validate, image build). It is not deployment
  or runtime validation.
- **Pending, not performed:** Terraform deployment, live API testing, live AWS Config
  evaluation, end-to-end execution, live API security tests and DAST. The application
  is not deployed.

## Security architecture and compliance (Member 1)

### STRIDE threat model
Full model: [`../security/stride-threat-model.md`](../security/stride-threat-model.md).
Trust boundaries considered:

| Boundary | Main threats considered | Controls |
|---|---|---|
| Client to WAF / API Gateway | Spoofing, injection, flooding, token theft | Cognito authorizer, WAF managed rules and rate limit, HTTPS, throttling |
| API Gateway to Lambda | Unintended invocation, tampered input | Scoped invoke permission, input validation, ABAC checks |
| Lambda to DynamoDB / SQS | Excess privilege, data disclosure | Separate least-privilege role, no `Scan`, encrypted data |
| ECS Fargate worker to AWS services | Credential misuse, poisoned messages | Separate task and execution roles, no inbound access, DLQ after 3 receives |

The model is a design document; its controls are verified only as far as the
evidence below.

### IAM separation and least-privilege validation
Policy documents were evaluated with the IAM Policy Simulator
(`aws iam simulate-custom-policy`):

| IAM policy | Simulation results |
|---|---|
| Lambda execution policy | 10/10 |
| ECS execution policy | 11/11 |
| ECS worker task policy | 17/17 |
| **Total** | **38 evaluations** |

Limits of this evidence:
- The evaluations tested the policy documents in isolation.
- They do not establish the effective permissions of deployed IAM roles.
- They are not live AWS or end-to-end application validation.
- The worker tests include a repeated `iam:PassRole` check, so the 17 worker
  evaluations cover 16 unique actions.
- PR #14 (ECS IAM policies) is merged into `main` as of `fae0070`. The roles are
  not deployed.

Sources: `../security/iam-role-matrix.md`, `../security/ecs-execution-iam-validation.md`,
`../security/ecs-worker-iam-validation.md`.

### AWS Config and compliance
- **Recorder:** `terraform/config.tf` records five resource types: DynamoDB table,
  IAM policy, EC2 security group, SQS queue and Secrets Manager secret.
- **Conformance pack** (`compliance/conformance-pack.yaml`), five rules:
  `DYNAMODB_TABLE_ENCRYPTION_ENABLED`, `DYNAMODB_PITR_ENABLED`,
  `IAM_POLICY_NO_STATEMENTS_WITH_FULL_ACCESS`, `VPC_SG_OPEN_ONLY_TO_AUTHORIZED_PORTS`,
  `SQS_QUEUE_NO_PUBLIC_ACCESS`.
- **Local validation:** `terraform validate` passed and the CloudFormation template
  passed `aws cloudformation validate-template`.
- **Limitation:** AWS Config has not been deployed. No live compliance evaluations
  and no COMPLIANT results exist.
- **Documented deviation:** Secrets Manager secrets are recorded, but the five-rule
  pack has no dedicated Secrets Manager encryption rule. The team kept the AWS-managed
  default key, so encryption must be verified separately from the deployed secret's
  configuration. See `../../compliance/compliance-matrix.md`.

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
