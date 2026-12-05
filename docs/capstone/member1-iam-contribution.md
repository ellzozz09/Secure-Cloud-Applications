## IAM Architecture and Least-Privilege Isolation

The application uses five separate IAM roles to isolate permissions across the CI/CD pipeline and AWS application components:

1. **GitHub OIDC role:** Enables GitHub Actions to authenticate through OpenID Connect. Its trust policy restricts access to the project's `main` branch. Terraform state access is scoped to the project's state bucket and lock file.
2. **Lambda API execution role:** Grants the API Lambda function access to the required DynamoDB operations and permission to publish task messages to the SQS queue.
3. **ECS task execution role:** Grants ECS the permissions required for ECR authentication and image retrieval, CloudWatch log-stream operations, and retrieval of the worker's runtime secret.
4. **ECS worker task role:** Grants the running worker application access to consume SQS messages, update task records in DynamoDB, and write X-Ray traces.
5. **API Gateway logging role:** Allows API Gateway to publish access logs to CloudWatch without granting application-data permissions.

A key security design decision is the separation of the ECS execution role from the ECS worker task role. Image retrieval and startup secret access belong to the execution role, while application runtime permissions belong to the worker task role. This reduces unnecessary access available to the running application.

### IAM Policy Validation

The Lambda application policy passed all 10 custom-policy IAM Policy Simulator tests: five expected allows and five expected implicit denies.

The ECS execution policy passed all 11 custom-policy simulator tests: seven expected allows and four expected implicit denies. Negative tests confirmed that the policy did not allow image publishing, application-level DynamoDB updates, SQS message consumption, or secret modification.

These tests validate the custom policy documents in isolation. They do not establish the effective permissions of deployed roles or successful live AWS execution.

### Outstanding Validation

The ECS worker application policy still requires independent simulator validation. Its permissions must also be reconciled with the approved implementation plan and the final worker implementation, particularly the requirements for `sqs:ChangeMessageVisibility` and `dynamodb:GetItem`.

The ECS execution policy has passed custom-policy simulation. Integration with the ECR repository and ECS infrastructure, and end-to-end validation, remain outstanding.

No live IAM role deployment or end-to-end AWS execution is claimed by this evidence.
