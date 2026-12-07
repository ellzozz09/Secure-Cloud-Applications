# M5 learning and handover guide

## 1. The project in one minute
A user signs in (Cognito) and sends a task to an API (WAF → API Gateway →
Lambda). Lambda saves it in DynamoDB as `PENDING` and puts a message in SQS. A
container on ECS Fargate reads the message and updates the status. Messages that
fail 3 times go to a dead-letter queue (DLQ).

بالمصري: الـ API بيستلم الطلب بسرعة ويحطه في طابور، والـ worker بيشتغل عليه على مهله.

This is the **design**. It is not deployed or verified yet; see `project-status.md`.

## 2. Components

### Terraform
- **What / why:** infrastructure as code, so changes are reviewed and repeatable.
- **Here:** `terraform/` defines VPC, DynamoDB, SQS, secret, backup, WAF, IAM, AWS Config. State is in S3 with a lock file.
- **Your job:** keep `fmt` and `validate` green; CI never applies. No member is authorized to deploy during this sprint.
- **Verify:** `terraform fmt -check -recursive; terraform init -backend=false; terraform validate`
- **Common errors:** reference to an undeclared resource; `.tf` file in the wrong folder (silently ignored).
- بالمصري: Terraform بيقرا فولدر واحد بس، فأي ملف بره `terraform/` كأنه مش موجود.

### Docker
- **What / why:** packages the worker with its dependencies.
- **Here:** two stages (build, runtime), base image pinned by digest, runs as UID 10001.
- **Your job:** make CI prove it builds and is not root.
- **Verify:** the `container-hardening` job.
- **Common errors:** wrong COPY path; writing to a read-only filesystem.

### GitHub Actions
- **What / why:** runs checks on every PR to `main`.
- **Here:** five independent jobs in `ci-security.yml`.
- **Your job:** pinned actions, minimum permissions, no stored AWS keys.
- **Verify:** the PR "Checks" tab.
- **Common errors:** `pytest` cannot import `src` (use `python -m pytest`); missing dependency.
- A red check blocks merging **only if** branch protection requires it. Confirm that setting.

### Security tools

| Tool | Checks | Does not check | Common failure |
|---|---|---|---|
| Bandit | Risky Python code (SAST) | Dependencies, logic | `eval`, weak crypto |
| pip-audit | Known CVEs in requirements (SCA) | Your own code, OS packages | Vulnerable version |
| Gitleaks | Secrets in Git history | Secrets already leaked elsewhere | Committed key: rotate it, deleting is not enough |
| pytest | Behaviour you wrote tests for | Anything untested | Assertion or import error |
| Terraform validate | Syntax and references | AWS quotas, permissions | Undeclared resource |
| ECR scan | Image CVEs after push | Not active yet | High/Critical finding |
| OWASP ZAP | Running API (DAST) | Not built yet | Needs deployed API and token |

### Secrets
- AWS Secrets Manager holds worker settings; services use IAM roles, not keys.
- GitHub uses OIDC: it gets short-lived credentials instead of storing an access key.
- بالمصري: OIDC يعني GitHub بيثبت هويته لـ AWS وياخد تصريح مؤقت، من غير ما تخزن باسورد.
- **Verify:** Gitleaks job; no `AKIA...` strings. **Common error:** "Not authorized to perform sts:AssumeRoleWithWebIdentity" means the token's branch or environment does not match the trust policy.

### IAM
- Separate roles: Lambda, ECS execution (starts the container), ECS task (the app itself), API Gateway logs, GitHub.
- بالمصري: execution role للي بيشغل الكونتينر، و task role للكود اللي جوه.
- The optional deploy role is off by default, trusts only the `m5-deploy` environment, and limits `iam:PassRole` to the two ECS roles.
- `Resource="*"` is used where AWS requires it (for example ECR login, `DescribeTaskDefinition`).
- **Verify:** IAM Policy Simulator after deployment. **Common error:** `AccessDenied` naming the missing action.

### Deployment (not active)
Deployment is on hold. No member is authorized to deploy during this sprint unless the team leader explicitly authorizes it.

The draft in `docs/security/deferred-workflows/` would: package Lambda with
SHA-256, build and push the image, fail on High/Critical ECR findings, sign with
Cosign, then update Lambda and ECS. It needs ECR, ECS, Lambda, the role and the
protected environment first. It builds the repository-root `Dockerfile`.

### Compliance
The crosswalk maps controls to GDPR, HIPAA and PCI DSS. It is **not** a
certification. A Terraform file is design evidence; only a live result is runtime evidence.

## 3. What is M5 work
Previously in the repository (your commits): CI security gates, PR template,
deployment draft and role, ECS IAM scoping, pipeline/secrets/compliance docs,
scan snapshot, incident runbook.

Added on `ci/m5-hardening-gates` with AI assistance (review it before you present it):
empty scans now fail, tool versions pinned, stray-Terraform gate, container job,
pipeline policy tests, status audit, this guide.

## 4. Problems and solutions
| Problem | Solution | State |
|---|---|---|
| Terraform referenced missing SQS/DynamoDB resources | M2's `data.tf` was merged | Confirm in CI |
| ECS permissions too broad | Scoped to service ARN and cluster | Merged |
| Gates could pass with nothing scanned | Fail closed | On this branch |
| M3 Terraform files outside `terraform/` | CI layout gate | Resolved: `terraform/api.tf` is in `terraform/`; the gate keeps new files there |

## 5. Interview questions
1. **Why pin actions to a SHA?** A tag can be moved to malicious code; a commit SHA cannot.
2. **SAST vs SCA vs DAST?** Your code, your dependencies, the running application.
3. **Why OIDC?** Short-lived credentials, nothing long-lived to leak, trust limited to a repo and branch or environment.
4. **Why no `terraform apply` in CI?** Team governance: no member may apply or deploy this sprint; deployment stays on hold unless the team leader explicitly authorizes it. This limits cost and damage.
5. **What is a DLQ?** It isolates messages that keep failing so they do not block others.
6. **Why non-root and read-only?** Limits what an attacker can do inside the container.
7. **Is the project GDPR compliant?** No claim. We mapped controls; compliance needs assessment and runtime evidence.
8. **Why ECS in public subnets?** To avoid NAT cost; the security group has no inbound rules. Private subnets with endpoints are stronger but cost more.
9. **What would you improve?** Plan in CI with a read-only role, image and IaC scanning, DAST, secret rotation.
10. **What does a green pipeline prove?** Only that those checks passed, not that the system is secure or deployed.
