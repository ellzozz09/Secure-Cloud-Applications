# ECS Execution Role IAM Policy Validation

## 1. Purpose

This document records the results of AWS IAM Policy Simulator tests performed against the custom ECS execution-role policy.

The objective is to verify that the execution policy allows the permissions required to start the ECS worker task while denying unrelated application permissions and write operations.

## 2. Test Method

- Test method: `aws iam simulate-custom-policy`
- Policy source: `terraform/security.tf` - `aws_iam_policy.ecs_execution`
- Policy simulation input: `terraform/.tmp/ecs-execution-policy-input.json`
- AWS Region: `us-east-1`
- AWS Account ID: `212810920501`
- ECR repository tested: `depi/background-worker`
- Worker log group: `/depi/dev/worker`
- Runtime secret: `depi-dev/worker/runtime-config`

The tests evaluated the custom policy in isolation. They did not evaluate the effective permissions of a deployed ECS role.

## 3. Positive Tests - Expected Allow

| # | IAM Action | Resource | Expected | Actual |
|---|---|---|---|---|
| 1 | `ecr:GetAuthorizationToken` | `*` | Allow | allowed |
| 2 | `ecr:BatchCheckLayerAvailability` | Worker ECR repository | Allow | allowed |
| 3 | `ecr:GetDownloadUrlForLayer` | Worker ECR repository | Allow | allowed |
| 4 | `ecr:BatchGetImage` | Worker ECR repository | Allow | allowed |
| 5 | `logs:CreateLogStream` | Worker log group | Allow | allowed |
| 6 | `logs:PutLogEvents` | Worker log group | Allow | allowed |
| 7 | `secretsmanager:GetSecretValue` | Worker runtime secret | Allow | allowed |

**Result: 7/7 positive tests passed.**

## 4. Negative Tests - Expected Deny

| # | IAM Action | Resource | Expected | Actual |
|---|---|---|---|---|
| 1 | `ecr:PutImage` | Worker ECR repository | Deny | implicitDeny |
| 2 | `dynamodb:UpdateItem` | Tasks DynamoDB table | Deny | implicitDeny |
| 3 | `sqs:ReceiveMessage` | Tasks SQS queue | Deny | implicitDeny |
| 4 | `secretsmanager:PutSecretValue` | Worker runtime secret | Deny | implicitDeny |

**Result: 4/4 negative tests passed.**

## 5. Overall Result

| Test Category | Passed | Total |
|---|---:|---:|
| Positive permission tests | 7 | 7 |
| Negative permission tests | 4 | 4 |
| **Total** | **11** | **11** |

All 11 policy-simulation tests produced the expected decisions.

## 6. Scope and Limitations

These results validate the custom IAM policy document in isolation. They do not establish that:

- The ECS execution role has been deployed.
- The policy is attached correctly to a deployed role.
- The ECR repository or ECS infrastructure exists.
- A live ECS task can successfully start, retrieve its secret, or write logs.
- The role's effective permissions are limited to this policy after considering other attached policies, permissions boundaries, SCPs, and resource policies.

No AWS infrastructure deployment was performed as part of this validation.

## 7. Remaining Work

- Reconcile the ECS worker task-role permissions with the approved implementation plan, particularly `sqs:ChangeMessageVisibility` and `dynamodb:GetItem`.
- Validate the ECS worker application policy separately.
- Confirm the ECR repository and ECS infrastructure definitions with Member 4.
- Complete end-to-end IAM validation after infrastructure integration.
- Update the IAM role matrix when the permission discrepancies and validation status are resolved.
