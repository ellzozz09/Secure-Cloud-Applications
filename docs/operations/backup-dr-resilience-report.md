# Backup, Disaster Recovery & Resilience Report

## 1. Purpose

This document describes the backup and disaster recovery configuration for the Secure Cloud Applications project and defines the resilience tests required to verify recovery behavior.

It distinguishes between infrastructure defined in Terraform and runtime tests that have not yet been executed.

## 2. Backup Infrastructure

| Component | Configuration |
|---|---|
| Backup service | AWS Backup |
| Backup vault | `${var.project_name}-backup-vault` |
| Vault encryption | Encrypted AWS Backup vault |
| Protected resource | DynamoDB Tasks Table |
| Backup frequency | Daily |
| Scheduled time | 02:00 UTC |
| Retention | 14 days |
| DynamoDB encryption | Server-side encryption enabled |
| Point-in-Time Recovery | Enabled |
| Backup selection | DynamoDB Tasks Table |

The backup infrastructure is defined in `terraform/data.tf`.

## 3. Disaster Recovery Strategy

### 3.1 ECS Fargate Multi-AZ Resilience

The application architecture places the ECS Fargate worker service across multiple Availability Zones.

The planned recovery test is:

1. Deploy and confirm that the ECS service has a running worker task.
2. Identify the Availability Zone hosting the running task.
3. Stop that task in a controlled resilience test.
4. Verify that ECS automatically replaces the stopped task.
5. Verify that queued SQS jobs remain available and are not lost during worker replacement.
6. Record the replacement duration and any observed interruption.

**Test status: NOT EXECUTED**

Reason: Live AWS infrastructure deployment and runtime testing are currently restricted.

### 3.2 DynamoDB Data Recovery

DynamoDB recovery is supported through Point-in-Time Recovery and AWS Backup.

The planned recovery test is:

1. Create a designated test item in the DynamoDB Tasks Table.
2. Record its identifier and creation time.
3. Modify or delete the test item in the controlled test environment.
4. Initiate recovery using DynamoDB PITR or an AWS Backup recovery point.
5. Restore the table to a separate recovery table rather than overwriting the original table.
6. Verify that the restored table contains the expected test item and data.
7. Record the recovery duration and the recovery point used.

**Test status: NOT EXECUTED**

Reason: Live AWS infrastructure deployment and recovery operations are currently restricted.

## 4. Recovery Metrics

The following metrics must be recorded during actual testing.

| Metric | Description | Result |
|---|---|---|
| ECS RTO | Time required for ECS to replace the failed worker task | Not measured |
| ECS RPO | Amount of queued work lost during the failure test | Not measured |
| DynamoDB RTO | Time required to restore the DynamoDB recovery table | Not measured |
| DynamoDB RPO | Difference between the failure point and the latest recoverable data point | Not measured |

No recovery-time or recovery-point guarantees are claimed before executing the tests.

## 5. Current Limitations

- The backup infrastructure has been defined in Terraform but has not been verified through a live AWS backup execution.
- ECS Multi-AZ task replacement has not been tested.
- SQS message preservation during worker failure has not been tested.
- DynamoDB PITR and AWS Backup restoration have not been executed.
- Actual RTO and RPO values remain unknown.
- Runtime recovery behavior cannot be confirmed until the infrastructure is deployed and the required tests are performed.

## 6. Conclusion

The project defines a backup strategy using AWS Backup and DynamoDB Point-in-Time Recovery. It also defines a Multi-AZ ECS worker recovery approach.

The required resilience tests remain pending because live deployment and AWS operations are restricted. The project must not be considered runtime-validated until these tests are executed and their results documented.

## 7. Ownership

**Member 2 — Cloud Infrastructure, Observability & Backup/DR**

Responsible for:
- Maintaining AWS Backup infrastructure.
- Maintaining DynamoDB recovery configuration.
- Coordinating ECS resilience testing with Member 4.
- Recording recovery metrics and test evidence.
- Maintaining this report.
