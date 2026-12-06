# ECS Worker Task Role IAM Policy Validation

## 1. Purpose

This document records the results of AWS IAM Policy Simulator tests performed against the custom ECS worker task-role policy.

The objective is to verify that the running worker application receives only the permissions required to consume SQS messages, update task records in DynamoDB, and write X-Ray tracing data.

## 2. Test Method

- Test method: `aws iam simulate-custom-policy`
- Policy source: `terraform/security.tf` - `aws_iam_policy.ecs_worker_app`
- Policy simulation input: `ecs-worker-policy-simulation.json`
- Temporary simulation requests: `.tmp/worker-sqs-simulation-input.json`, `.tmp/worker-dynamodb-simulation-input.json`, `.tmp/worker-xray-simulation-input.json`, `.tmp/worker-negative-simulation-input.json`
- AWS Region: `us-east-1`
- SQS queue: `depi-dev-tasks-queue`
- DynamoDB table: `depi-dev-tasks-table`

The tests evaluated the custom policy in isolation. They did not evaluate the effective permissions of a deployed ECS worker task role.

## 3. SQS Permissions

### Positive Tests - Expected Allow

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `sqs:GetQueueUrl` | Allow | allowed |
| 2 | `sqs:ReceiveMessage` | Allow | allowed |
| 3 | `sqs:DeleteMessage` | Allow | allowed |

### Negative Tests - Expected Deny

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `sqs:SendMessage` | Deny | implicitDeny |

**Result: 4/4 SQS tests passed.**

## 4. DynamoDB Permissions

### Positive Tests - Expected Allow

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `dynamodb:UpdateItem` | Allow | allowed |

### Negative Tests - Expected Deny

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `dynamodb:GetItem` | Deny | implicitDeny |
| 2 | `dynamodb:DeleteItem` | Deny | implicitDeny |
| 3 | `dynamodb:PutItem` | Deny | implicitDeny |

**Result: 4/4 DynamoDB tests passed.**

## 5. X-Ray and Privilege-Boundary Permissions

### Positive Tests - Expected Allow

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `xray:PutTraceSegments` | Allow | allowed |
| 2 | `xray:PutTelemetryRecords` | Allow | allowed |

### Negative Tests - Expected Deny

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `iam:PassRole` | Deny | implicitDeny |
| 2 | `secretsmanager:GetSecretValue` | Deny | implicitDeny |
| 3 | `ecr:BatchGetImage` | Deny | implicitDeny |

**Result: 5/5 X-Ray and privilege-boundary tests passed.**

## 6. Explicit Prohibited-Action Tests

The following additional negative tests verify that the worker cannot perform destructive DynamoDB operations or IAM administration.

| # | IAM Action | Expected | Actual |
|---|---|---|---|
| 1 | `dynamodb:DeleteTable` | Deny | implicitDeny |
| 2 | `dynamodb:Scan` | Deny | implicitDeny |
| 3 | `iam:CreateRole` | Deny | implicitDeny |
| 4 | `iam:PassRole` | Deny | implicitDeny |

**Result: 4/4 explicit prohibited-action tests passed.**

## 7. Overall Result

| Test Category | Passed | Total |
|---|---:|---:|
| SQS permissions | 4 | 4 |
| DynamoDB permissions | 4 | 4 |
| X-Ray and privilege boundaries | 5 | 5 |
| Explicit prohibited actions | 4 | 4 |
| **Total evaluations** | **17** | **17** |

All 17 policy-simulation evaluations produced the expected decisions.

Note: `iam:PassRole` was tested in two separate negative-test groups.

## 8. Scope and Limitations

These results validate the custom IAM policy document in isolation. They do not establish that:

- The ECS worker task role has been deployed.
- The policy is attached correctly to a deployed role.
- The role's effective permissions are limited to this policy after considering other attached policies, permissions boundaries, SCPs, and resource policies.
- The SQS queue or DynamoDB table exists or is accessible at runtime.
- A live ECS worker can successfully consume messages, update task records, or publish X-Ray traces.
- The complete application workflow works end-to-end.

The current worker implementation uses SQS `GetQueueUrl`, `ReceiveMessage`, and `DeleteMessage`, DynamoDB `UpdateItem`, and X-Ray tracing operations.

The implementation-plan reference blueprint also identifies `sqs:ChangeMessageVisibility` and `dynamodb:GetItem`. These permissions were not added to the current policy because the inspected worker implementation does not currently use those operations. Reassess them if Member 4 changes the worker implementation.

The worker's task-processing implementation and end-to-end workflow validation remain outstanding.

No AWS infrastructure deployment was performed as part of this validation.

## 9. Remaining Work

- Confirm the final worker implementation and required IAM actions with Member 4.
- Reconcile the worker task role with the final ECS task definition.
- Confirm the policy is attached to the correct ECS task role after deployment.
- Complete end-to-end IAM validation after infrastructure integration.
- Update the IAM role matrix and capstone report with the final validation status.