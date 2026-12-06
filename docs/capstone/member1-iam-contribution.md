## IAM Architecture and Least-Privilege Isolation

The application uses five separate IAM roles to isolate permissions across the CI/CD pipeline and AWS application components:

1. **GitHub OIDC role:** Enables GitHub Actions to authenticate through OpenID Connect. Its trust policy restricts access to the project's `main` branch. Terraform state access is scoped to the project's state bucket and lock file.
2. **Lambda API execution role:** Grants the API Lambda function access to the required DynamoDB operations and permission to publish task messages to the SQS queue.
3. **ECS task execution role:** Grants ECS the permissions required for ECR authentication and image retrieval, CloudWatch log-stream operations, and retrieval of the worker's runtime secret.
4. **ECS worker task role:** Grants the running worker application access to consume SQS messages, update task records in DynamoDB, and write X-Ray traces.
5. **API Gateway logging role:** Allows API Gateway to publish access logs to CloudWatch without granting application-data permissions.

A key security design decision is the separation of the ECS execution role from the ECS worker task role. Image retrieval and startup secret access belong to the execution role, while application runtime permissions belong to the worker task role. This reduces unnecessary access available to the running application.

### IAM Policy Validation

All three custom IAM policy documents passed custom-policy IAM Policy Simulator validation:

- **Lambda application policy:** 10/10 tests passed (five expected allows and five expected implicit denies).
- **ECS execution policy:** 11/11 tests passed (seven expected allows and four expected implicit denies).
- **ECS worker task policy:** 17/17 evaluations passed, covering SQS consumption, DynamoDB task-status updates, X-Ray tracing, and explicit privilege-boundary checks.

Detailed ECS execution-role results are documented in `docs/security/ecs-execution-iam-validation.md`. Detailed ECS worker task-role results are documented in `docs/security/ecs-worker-iam-validation.md`.

These tests validate the custom policy documents in isolation. They do not establish the effective permissions of deployed roles or successful live AWS execution.

### Outstanding Validation

The worker task-role policy must be reconciled with Member 4's final worker implementation and ECS task definition. The implementation-plan reference blueprint includes `sqs:ChangeMessageVisibility` and `dynamodb:GetItem`, which are not currently used by the inspected worker code. Any changes to the worker implementation must trigger a review of its required permissions.

Integration of the ECS execution and worker task roles with the final ECS infrastructure, and end-to-end validation, remain outstanding.

No live IAM role deployment or end-to-end AWS execution is claimed by this evidence.