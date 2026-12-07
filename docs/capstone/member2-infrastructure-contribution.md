# Cloud Infrastructure, Network Security, Observability & Backup/DR

**Project:** Secure Cloud Applications, DevOps & Compliance by Design
**Owner:** Member 2 — Cloud Infrastructure, Observability & Backup/DR
**Region:** `us-east-1`
**Status:** Terraform configuration and supporting documentation prepared locally. AWS deployment and live runtime verification have not been performed.

## 1. Infrastructure Architecture

The application uses a serverless API architecture with a containerized background worker. The intended processing flow is:

1. A client sends requests through AWS WAF to API Gateway.
2. API Gateway invokes the Lambda API handler.
3. Lambda stores task records in DynamoDB and sends background-task messages to SQS.
4. The ECS Fargate worker polls SQS, processes messages, and updates task records in DynamoDB.
5. Messages that exceed the configured retry limit are routed to the SQS dead-letter queue.
6. Secrets Manager provides the worker's runtime configuration parameters, such as queue and table names, AWS Region, and processing settings.
7. CloudWatch and X-Ray are intended to support logging, monitoring, and distributed tracing.

The architecture uses separate public and private subnet tiers across two Availability Zones.

### VPC and subnet configuration

The Terraform configuration defines a VPC with CIDR `10.20.0.0/16`.

| Subnet | CIDR | Intended purpose |
|---|---|---|
| Public AZ 1 | `10.20.1.0/24` | Public-facing infrastructure |
| Public AZ 2 | `10.20.2.0/24` | Public-facing infrastructure |
| Private AZ 1 | `10.20.11.0/24` | Private workload/network tier |
| Private AZ 2 | `10.20.12.0/24` | Private workload/network tier |

An Internet Gateway is attached to the VPC, and the public route table has a default route to the Internet Gateway. Private subnets use a separate route table.

S3 and DynamoDB Gateway Endpoints are associated with the private route table. The design does not configure a NAT Gateway or paid Interface Endpoints.

These details describe the local Terraform configuration; they do not establish that the VPC or its resources have been deployed.

### ECS Worker Network Placement

The ECS Fargate service in `terraform/ecs.tf` is configured to use the two public subnets across separate Availability Zones, with public IP assignment enabled and `desired_count = 0`. This is Terraform configuration only; no running task or runtime connectivity is claimed.

The worker Security Group is defined in `terraform/ecs.tf`. It has no ingress rules and one egress rule: TCP 443 to `0.0.0.0/0`. This restricts egress by protocol and port but does not restrict destination addresses to S3 or DynamoDB. Its creation and runtime behavior in AWS are unverified.

The ECS worker's public-subnet route is through the Internet Gateway. The S3 and DynamoDB Gateway Endpoints are associated only with the private route table, so the public-subnet worker does not use them. Those endpoints and the private NACL rules apply to workloads placed in the private subnets.

## 2. Network Security Controls

### Network Access Control Lists

The configured NACL rules in `terraform/network.tf` are:

| NACL | Direction | Protocol | Port range | Source / Destination |
|---|---|---|---|---|
| Public | Inbound | TCP | 1024–65535 | `0.0.0.0/0` |
| Public | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Inbound | TCP | 1024–65535 | Each of the 26 S3/DynamoDB service CIDRs listed below |
| Private | Outbound | TCP | 443 | Each of the same 26 S3/DynamoDB service CIDRs listed below |

Each private-NACL CIDR creates one rule numbered 100–125 in each direction. The outbound rule permits an HTTPS request to the service CIDR; the inbound ephemeral-port rule permits its TCP response. NACLs are stateless, so both rules are needed. The inbound rule also permits new connections from a listed CIDR to ephemeral destination ports; NACLs do not track connection state. These rules do not permit other private-subnet traffic unless separately allowed.

| Rule number | Service CIDR (inbound source and outbound destination) |
|---:|---|
| 100 | `1.178.4.0/23` |
| 101 | `1.178.6.0/24` |
| 102 | `16.15.112.0/21` |
| 103 | `16.15.120.0/22` |
| 104 | `16.15.156.0/22` |
| 105 | `16.15.160.0/19` |
| 106 | `16.15.192.0/18` |
| 107 | `16.15.64.0/19` |
| 108 | `16.15.96.0/20` |
| 109 | `16.182.0.0/16` |
| 110 | `18.34.0.0/19` |
| 111 | `18.34.232.0/21` |
| 112 | `3.2.103.0/24` |
| 113 | `3.2.104.0/24` |
| 114 | `3.2.64.0/23` |
| 115 | `3.2.74.0/24` |
| 116 | `3.218.180.0/22` |
| 117 | `3.5.0.0/19` |
| 118 | `35.71.68.0/22` |
| 119 | `35.71.76.0/22` |
| 120 | `44.192.134.240/28` |
| 121 | `44.192.140.64/28` |
| 122 | `52.119.224.0/20` |
| 123 | `52.216.0.0/15` |
| 124 | `52.94.0.0/22` |
| 125 | `54.231.0.0/16` |

The private rules are region-specific values for `us-east-1`. Verify or refresh them against AWS's published service ranges if the deployment Region or published ranges change. NACL entries cannot use AWS-managed prefix lists.

The 26 private rules per direction exceed AWS's default quota of 20. Before a future deployment, the quota must be increased to 40 entries per direction for the target account and Region, subject to AWS approval. AWS documents the maximum as 40 per direction and notes that higher rule counts might affect network performance. No quota increase or deployment is claimed here.

### Security Groups

The configured ECS worker Security Group in `terraform/ecs.tf` has:

- No ingress rules.
- One egress rule: TCP 443 to `0.0.0.0/0`.

This permits HTTPS to any IPv4 destination; it is not an S3/DynamoDB-only destination allowlist. The Security Group is configured locally, but AWS deployment and runtime behavior have not been verified.

### VPC Gateway Endpoints

The configuration defines two Gateway Endpoints:

| Endpoint | Type | Associated route table | Purpose |
|---|---|---|---|
| S3 | Gateway | Private route table | Private subnet access to S3 |
| DynamoDB | Gateway | Private route table | Private subnet access to DynamoDB |

No custom restrictive endpoint policy is verified in the reviewed source material. The endpoint definitions should not be described as having custom policy restrictions unless the final Terraform configuration confirms them.

## 3. Observability and Monitoring

### CloudWatch Logs

The Terraform configuration defines the following log groups:

- `/depi/dev/api`
- `/depi/dev/worker`

Both are configured with seven-day retention.

### CloudWatch Dashboard

The locally configured dashboard includes metrics for:

- SQS main queue and dead-letter queue depth.
- DynamoDB consumed read capacity.
- DynamoDB consumed write capacity.
- DynamoDB throttling.

API Gateway method metrics are enabled, and API Gateway 4xx/5xx and Lambda error alarms are configured in Terraform. The dashboard currently lacks API latency, Lambda error, and ECS health widgets. No live telemetry has been verified because the resources have not been deployed. ECS health monitoring remains outstanding.

The existence of log groups and dashboard widgets in Terraform does not establish that deployed services are currently publishing logs or metrics.

### AWS X-Ray

Lambda active tracing and API Gateway stage tracing are configured in Terraform. The worker code is instrumented and has X-Ray permissions, but the ECS task definition has no X-Ray daemon or collector container, so worker trace delivery is incomplete. End-to-end trace delivery has not been runtime-verified, and the project should not claim a complete distributed trace until the integrated application has been tested.

## 4. Backup and Disaster Recovery

### Backup configuration

The Terraform configuration in `terraform/data.tf` defines an AWS Backup strategy for the DynamoDB Tasks Table.

| Component | Configuration |
|---|---|
| Backup service | AWS Backup |
| Backup vault | `${var.project_name}-backup-vault` |
| Vault encryption | Encrypted AWS Backup vault |
| Protected resource | DynamoDB Tasks Table |
| Frequency | Daily |
| Scheduled time | 02:00 UTC |
| Retention | 14 days |
| DynamoDB encryption | Server-side encryption enabled |
| Point-in-Time Recovery | Enabled |

The backup configuration is defined locally in Terraform. No live backup execution or restore operation has been verified.

### ECS Fargate resilience

The planned ECS resilience test is intended to verify that the service replaces a stopped worker task and that queued SQS messages remain available.

The test procedure is:

1. Deploy and confirm that the ECS service has a running worker task.
2. Identify the Availability Zone hosting the task.
3. Stop the task during a controlled resilience test.
4. Verify that ECS replaces the stopped task.
5. Verify that queued SQS messages remain available.
6. Record the recovery duration and any observed interruption.

**Test status: NOT EXECUTED.**

Live AWS deployment and runtime testing are restricted for this project.

### DynamoDB recovery

The planned DynamoDB recovery test uses PITR or an AWS Backup recovery point.

The test procedure is:

1. Create a designated test item in the DynamoDB Tasks Table.
2. Record its identifier and creation time.
3. Modify or delete the test item in the controlled test environment.
4. Initiate recovery through PITR or AWS Backup.
5. Restore to a separate recovery table.
6. Verify that the restored table contains the expected test item.
7. Record the recovery duration and recovery point.

**Test status: NOT EXECUTED.**

No live DynamoDB restore has been performed.

### Recovery metrics

| Metric | Description | Result |
|---|---|---|
| ECS RTO | Time required for ECS to replace a failed worker task | Not measured |
| ECS RPO | Amount of queued work lost during the failure test | Not measured |
| DynamoDB RTO | Time required to restore the recovery table | Not measured |
| DynamoDB RPO | Difference between the failure point and the latest recoverable data point | Not measured |

No recovery-time or recovery-point guarantees are claimed before the tests are executed.

## 5. Implementation and Verification Status

| Deliverable | Status |
|---|---|
| Multi-AZ VPC and subnet configuration | Configured locally |
| Public and private route tables | Configured locally |
| S3 and DynamoDB Gateway Endpoints | Configured locally |
| Public and private NACL rules | Configured locally; private NACL quota increase to 40 per direction required before deployment |
| Worker Security Group | Defined in `terraform/ecs.tf`; no ingress and TCP 443 egress to `0.0.0.0/0`; deployment/runtime behavior unverified |
| DynamoDB, SQS and DLQ | Configured locally |
| Secrets Manager runtime configuration | Configured locally |
| AWS Backup vault and backup plan | Configured locally |
| DynamoDB PITR configuration | Configured locally |
| CloudWatch log groups | Configured locally |
| SQS and DynamoDB dashboard widgets | Configured locally |
| API Gateway and Lambda monitoring | Method metrics and API 4xx/5xx and Lambda error alarms defined in Terraform; dashboard widgets absent and live telemetry unverified |
| ECS monitoring | Dashboard health widget and runtime health monitoring remain outstanding |
| Active X-Ray tracing | Lambda and API Gateway tracing configured; worker trace delivery incomplete; end-to-end runtime verification pending |
| ECS resilience test | Not executed |
| DynamoDB restore test | Not executed |
| RTO/RPO measurements | Not measured |
| AWS deployment and runtime verification | Not performed |

## 6. Limitations and Outstanding Work

The current evidence is based on local Terraform configuration and supporting documentation. It does not establish deployed AWS behavior.

The following activities remain outstanding:

1. Obtain approval for a private NACL quota increase from 20 to 40 rules per direction in the target account and Region before any future deployment; refresh the regional service CIDRs when needed.
2. Add API latency and Lambda error widgets to the CloudWatch dashboard, then verify telemetry after an authorized deployment.
3. Add ECS task health dashboard/monitoring integration and verify it after an authorized deployment.
4. Configure worker X-Ray daemon/collector delivery and verify end-to-end traces after an authorized deployment.
5. Coordinate and execute the ECS resilience test when deployment is authorized.
6. Execute the DynamoDB recovery test when deployment is authorized.
7. Record actual RTO/RPO measurements and supporting evidence after the tests.
8. Update the network, observability, and recovery documentation if the final integrated architecture changes.

**Conclusion:** The project defines its cloud network topology, subnet-level network controls, Gateway Endpoints, monitoring foundations, and DynamoDB backup/recovery configuration in Terraform. These provide a documented infrastructure and resilience design. However, deployment, runtime monitoring, distributed tracing, and disaster recovery testing remain outstanding. The project must not be described as runtime-validated until the relevant tests have been performed and evidenced.
