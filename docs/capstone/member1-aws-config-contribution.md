## AWS Config Compliance and Configuration Monitoring

### Compliance Monitoring Architecture

The project uses AWS Config to evaluate selected security configurations through a five-rule conformance pack. The Terraform configuration defines the AWS Config recorder, delivery channel, and conformance pack.

The recorder is configured to record the following resource types:

- `AWS::DynamoDB::Table`
- `AWS::IAM::Policy`
- `AWS::EC2::SecurityGroup`
- `AWS::SQS::Queue`
- `AWS::SecretsManager::Secret`

Configuration history is delivered to a dedicated Amazon S3 bucket. The bucket configuration includes S3 Block Public Access, server-side encryption using SSE-S3 (`AES256`), and a bucket policy that permits the AWS Config service to deliver configuration data.

### Conformance Pack Rules

The project defines five AWS-managed AWS Config rules:

| AWS Config Rule | Resource Type | Security Objective |
|---|---|---|
| `DYNAMODB_TABLE_ENCRYPTION_ENABLED` | DynamoDB table | Verify encryption at rest is enabled. |
| `DYNAMODB_PITR_ENABLED` | DynamoDB table | Verify point-in-time recovery is enabled. |
| `IAM_POLICY_NO_STATEMENTS_WITH_FULL_ACCESS` | IAM policy | Detect customer-managed policies containing unrestricted service permissions. |
| `VPC_SG_OPEN_ONLY_TO_AUTHORIZED_PORTS` | Security group | Evaluate unrestricted public inbound access. |
| `SQS_QUEUE_NO_PUBLIC_ACCESS` | SQS queue | Detect queue policies that allow public access. |

Each rule evaluates a specific configuration property. A `COMPLIANT` result for an individual rule does not establish that the entire resource or application is secure.

### Documented Design Deviation: Secrets Manager Encryption

The original implementation plan proposed a Secrets Manager customer-managed-key check using `SECRETSMANAGER_USING_CMK`.

The team retained the AWS-managed default KMS key rather than introducing a customer-managed key. Consequently, this rule was not selected. The fifth conformance-pack rule is instead `SQS_QUEUE_NO_PUBLIC_ACCESS`.

Secrets Manager resources are still included in AWS Config recording, and their encryption configuration is intended to be verified separately using deployed resource configuration and AWS evidence.

This is a documented design deviation, not evidence that the conformance pack evaluates Secrets Manager encryption.

### Local Validation Evidence

The Terraform configuration passed `terraform validate`, with two deprecation warnings in `terraform/data.tf` concerning the DynamoDB table's `hash_key` and `range_key` arguments.

The conformance-pack CloudFormation template passed AWS CLI validation using `aws cloudformation validate-template`, which returned `Parameters: []` without validation errors.

These checks establish that the local Terraform configuration and CloudFormation template passed their respective validation commands. The compliance matrix also records successful Terraform plan generation, with no resources applied.

### Deployment Status and Limitations

The AWS Config recorder and conformance pack have not been deployed. Therefore:

- No live AWS Config rule evaluations are available.
- No resource has an evidenced live `COMPLIANT` or `NON_COMPLIANT` result from this conformance pack.
- Configuration validation does not establish runtime effectiveness.
- AWS Config evaluations do not independently establish GDPR, HIPAA, or PCI DSS compliance.

After deployment, evidence should include each rule's evaluation status, resource identifier, evaluation timestamp, non-compliance reason where applicable, and remediation action if required.

**Current status:** The Terraform Config resources and conformance-pack template have been created and locally validated. Deployment and live compliance evaluation remain pending.
