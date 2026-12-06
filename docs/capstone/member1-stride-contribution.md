## STRIDE Threat Modeling and Security Boundaries

### Threat Modeling Approach

The project uses the STRIDE methodology to identify security threats across the Cloud-Native Background Task Manager. The threat model focuses on the interactions between authenticated users, AWS application services, background processing components, and supporting security services.

The architecture is divided into four primary trust boundaries:

1. **Client to WAF and API Gateway:** Protects the public API from unauthorized requests, injection attempts, malformed input, and excessive traffic. Planned controls include Cognito authentication, HTTPS, AWS WAF managed rules, and rate-based restrictions.
2. **API Gateway to Lambda:** Controls service-to-service invocation and request processing. Planned controls include restricted Lambda invocation permissions, input validation, authorization checks, and API throttling.
3. **Lambda to DynamoDB and SQS:** Protects application data and task-message operations. Controls include resource-scoped IAM permissions, task-ownership validation, message validation, encryption at rest, and DynamoDB point-in-time recovery.
4. **ECS Fargate worker to AWS services:** Protects background processing and its access to SQS, DynamoDB, and required startup secrets. The design uses separate ECS execution and task roles, a worker security group with no inbound rules and outbound TCP 443 only, container image scanning, and SQS dead-letter handling.

### STRIDE Threat Analysis

The threat model identifies six categories of threats:

| Category | Identified Threat | Planned Security Controls |
|---|---|---|
| Spoofing | An attacker impersonates a legitimate user using a stolen or forged identity token. | Cognito authentication, token validation, HTTPS, and authorization checks. |
| Tampering | An attacker modifies API requests or submits manipulated queue messages. | Input validation, message validation, scoped IAM permissions, and controlled API access. |
| Repudiation | A user denies submitting a task, or an action cannot be attributed to its originating component. | CloudWatch logs, API access logging, correlation identifiers, and CloudTrail events. |
| Information Disclosure | A user accesses another user's task, or sensitive information is exposed through logs or configuration. | Task-ownership checks, least-privilege IAM, encryption, Secrets Manager, and careful log handling. |
| Denial of Service | An attacker floods the API or causes repeated worker failures. | WAF rate-based rules, API throttling, SQS buffering, worker failure handling, and a dead-letter queue. |
| Elevation of Privilege | A compromised application component uses excessive IAM permissions to access unrelated resources. | Separate service roles, resource-scoped policies, IAM policy validation, and restrictions on unnecessary actions. |

### Security Design Decisions

Three important decisions guide the threat model:

- **Identity and authorization:** Authentication alone is insufficient. The API must also validate authorization claims and enforce ownership of user tasks.
- **IAM isolation:** Lambda, ECS execution, ECS worker, API Gateway logging, and GitHub Actions use separate IAM roles to limit the permissions available to each component.
- **Worker isolation:** The approved design specifies an ECS worker security group with no inbound rules and outbound TCP 443 only. Its deployed configuration has not been verified because the project has not been deployed. Its execution role handles image retrieval, logging, and startup secret access, while its task role is intended for application runtime operations.

### Residual Risks and Validation Requirements

The threat model remains an initial design that must evolve with implementation. Cognito authorization and task ownership, WAF behavior, worker security-group restrictions, container hardening, secrets rotation, backup recovery, and incident response require appropriate validation.

The ECS worker IAM permissions also require reconciliation with the approved implementation plan and final worker behavior, particularly `sqs:ChangeMessageVisibility` and `dynamodb:GetItem`.

AWS Config evaluations provide configuration evidence but do not independently establish compliance with GDPR, HIPAA, or PCI DSS.

No claim of complete threat mitigation or live security validation is made solely on the basis of this threat model.
