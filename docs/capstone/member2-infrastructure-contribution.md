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

The intended ECS Fargate worker placement uses the two public subnets across separate Availability Zones, with public IP assignment enabled.

The worker Security Group is intended to allow no inbound traffic and outbound TCP 443 only. Its final implementation status must be verified against the integrated Terraform configuration.

This design provides the worker with outbound connectivity without requiring a NAT Gateway.

## 2. Network Security Controls

### Network Access Control Lists

The configured NACL rules are:

| NACL | Direction | Protocol | Port range | Source / Destination |
|---|---|---|---|---|
| Public | Inbound | TCP | 1024–65535 | `0.0.0.0/0` |
| Public | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Inbound | TCP | 443 | `10.20.0.0/16` |
| Private | Inbound | TCP | 1024–65535 | `0.0.0.0/0` |
| Private | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Outbound | TCP | 1024–65535 | `10.20.0.0/16` |

NACLs are stateless subnet-level controls, so inbound and outbound traffic must be explicitly permitted. The configured ephemeral-port rules are broad and should not be interpreted as narrowly scoped application-level access controls. Workload-level restrictions must be enforced through Security Groups.

### Security Groups

The architecture policy requires the ECS worker Security Group to have:

- No inbound rules.
- Outbound TCP 443 to `0.0.0.0/0`.

The architecture document records this Security Group as planned and assigns its implementation to Member 1. Its implementation status must be confirmed against the final integrated Terraform configuration before it is described as an implemented control.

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

The following monitoring integrations remain dependent on application-resource integration:

- API Gateway latency.
- Lambda errors.
- ECS task health.

The existence of log groups and dashboard widgets in Terraform does not establish that deployed services are currently publishing logs or metrics.

### AWS X-Ray

The IAM configuration includes X-Ray trace-submission permissions for the application roles. However, IAM permissions alone do not enable active distributed tracing.

Runtime tracing configuration and end-to-end trace verification remain outstanding. The project should not claim that a complete distributed trace has been captured until the integrated application has been tested.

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
| Public and private NACL rules | Configured locally |
| Worker Security Group | Verify against final integrated Terraform; architecture document records it as planned |
| DynamoDB, SQS and DLQ | Configured locally |
| Secrets Manager runtime configuration | Configured locally |
| AWS Backup vault and backup plan | Configured locally |
| DynamoDB PITR configuration | Configured locally |
| CloudWatch log groups | Configured locally |
| SQS and DynamoDB dashboard widgets | Configured locally |
| API Gateway and Lambda monitoring | Pending application-resource integration |
| ECS monitoring | Pending application-resource integration |
| Active X-Ray tracing | Pending runtime integration |
| ECS resilience test | Not executed |
| DynamoDB restore test | Not executed |
| RTO/RPO measurements | Not measured |
| AWS deployment and runtime verification | Not performed |

## 6. Limitations and Outstanding Work

The current evidence is based on local Terraform configuration and supporting documentation. It does not establish deployed AWS behavior.

The following activities remain outstanding:

1. Confirm the final worker Security Group resource and its rules in the integrated Terraform configuration.
2. Integrate API Gateway and Lambda monitoring with Member 3's application resources.
3. Integrate ECS monitoring with Member 4's worker resources.
4. Complete runtime X-Ray configuration and end-to-end trace verification.
5. Coordinate and execute the ECS resilience test when deployment is authorized.
6. Execute the DynamoDB recovery test when deployment is authorized.
7. Record actual RTO/RPO measurements and supporting evidence after the tests.
8. Update the network, observability, and recovery documentation if the final integrated architecture changes.

**Conclusion:** The project defines its cloud network topology, subnet-level network controls, Gateway Endpoints, monitoring foundations, and DynamoDB backup/recovery configuration in Terraform. These provide a documented infrastructure and resilience design. However, deployment, runtime monitoring, distributed tracing, and disaster recovery testing remain outstanding. The project must not be described as runtime-validated until the relevant tests have been performed and evidenced.
