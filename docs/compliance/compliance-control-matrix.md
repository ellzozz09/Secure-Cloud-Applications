# Compliance Control Matrix — Engineering Crosswalk

## Purpose and limitations

This is an illustrative engineering crosswalk for selected controls in GDPR,
the HIPAA Security Rule, and PCI DSS v4.0.1. It is not legal advice, a formal
compliance assessment, an attestation, or a claim of certification.

The project's data-processing scope has not been established here. Whether
GDPR, HIPAA, or PCI DSS applies depends on the actual data, users, services,
and organizational roles. In particular, no evidence reviewed for this
crosswalk establishes that the application processes personal data, ePHI, or
cardholder data.

A control reference below indicates a possible relationship, not that the
project satisfies the referenced law or standard. Confirm applicability and
interpretation with the relevant privacy/security owner and, where applicable,
a qualified assessor.

## Status definitions

- **In repository:** code or documentation exists. Not proof of deployment.
- **Tested locally / in CI:** automated tests exercised it without AWS.
- **Live verification pending:** nothing has been verified in a deployed environment.

## Selected control crosswalk

| Control area | Illustrative references | Evidence | Status |
|---|---|---|---|
| Identity and least privilege | GDPR Art. 25, 32; HIPAA §164.312(a), (d); PCI DSS 7, 8 | `terraform/security.tf`, `terraform/compute.tf`, `src/api/validators.py`, `tests/unit/test_api_handlers.py` | In repository; ECS policies pending; live verification pending |
| Web perimeter | GDPR Art. 32; PCI DSS 1, 6.4.2 | `terraform/waf.tf`, `terraform/api.tf` | In repository; live verification pending |
| Encryption at rest and in transit | GDPR Art. 32; HIPAA §164.312(a)(2)(iv), (e); PCI DSS 3, 4 | DynamoDB and SQS encryption in `terraform/data.tf`; HTTPS-only API Gateway endpoint | In repository; live verification pending |
| Secure software changes | GDPR Art. 32; HIPAA §164.308(a)(1); PCI DSS 6, 11 | `.github/workflows/ci-security.yml`, `tests/security/` | In repository; DAST not implemented |
| Monitoring and audit | GDPR Art. 32; HIPAA §164.312(b); PCI DSS 10 | `terraform/config.tf`, `terraform/monitoring.tf`, API access logs (7-day retention) | In repository; 7 days is far short of PCI DSS log retention; live verification pending |
| Backup and recovery | GDPR Art. 32; HIPAA §164.308(a)(7) | PITR and AWS Backup plan in `terraform/data.tf` | In repository; no restore test |
| Secrets and incident response | GDPR Art. 32-34; HIPAA §164.308(a)(6); PCI DSS 12.10 | `docs/security/secrets-management-plan.md`, `docs/security/app-incident-response-playbook.md` | Documented; not exercised; no rotation |

## Evidence required before making compliance claims

For each applicable control, collect and review dated evidence from the
deployed environment, such as approved IAM policies, configuration and
encryption settings, access and audit logs, scan results, test results, backup
restore results, and incident-response records. Record the assessed scope,
owner, resource, result, evidence date, and remediation.

Do not label a framework, system, or control **compliant** based only on a
Terraform file, a plan, a local scan, or an AWS Config rule definition. An AWS
Config `COMPLIANT` result applies only to that rule evaluation and resource; it
does not certify the application or the project against GDPR, HIPAA, or PCI
DSS.
