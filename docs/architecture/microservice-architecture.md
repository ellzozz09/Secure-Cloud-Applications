
# Microservice Architecture & Network Security Policy

## 1. Document Purpose

This document describes the target architecture and current infrastructure configuration of the DEPI Project 5 application.

It covers:
- Application components and communication flow.
- VPC network topology.
- Network Access Control Lists (NACLs).
- Security Group policy requirements.
- VPC Gateway Endpoint usage.
- Observability and security integration status.

**Implementation status:** This document describes the local Terraform configuration and intended architecture. It does not claim that AWS resources have been deployed or runtime tests have been performed.

## 2. Target Microservice Architecture

The application follows a serverless API and containerized background-worker architecture.

```mermaid
flowchart TD
    Client[Client]
    Cognito[Amazon Cognito]
    WAF[AWS WAF Web ACL]
    APIGW[API Gateway]
    Lambda[Lambda API Handler]
    DDB[(DynamoDB Tasks Table + UserSubIndex)]
    SQS[SQS Tasks Queue]
    DLQ[SQS Dead-Letter Queue]
    ECR[Amazon ECR]
    ECS[ECS Fargate Worker]
    Secrets[Secrets Manager]
    CW[CloudWatch Logs and Dashboard]
    XR[AWS X-Ray]

    Client -->|Sign in| Cognito
    Client -->|HTTPS + ID token| WAF
    WAF --> APIGW
    APIGW --> Lambda
    Lambda --> DDB
    Lambda --> SQS
    SQS -->|After 3 failed receives| DLQ
    ECR -->|Container image| ECS
    ECS -->|Polls for messages| SQS
    ECS --> DDB
    Secrets -->|Runtime configuration| ECS

    Lambda -. logs and metrics .-> CW
    ECS -. logs and metrics .-> CW
    APIGW -. logs and metrics .-> CW
    Lambda -. tracing .-> XR
    ECS -. tracing .-> XR
```

### Component Responsibilities

| Component | Responsibility | Current status |
|---|---|---|
| Amazon Cognito | User authentication and identity token issuance | User pool and client defined in Terraform; deployment/runtime unverified |
| AWS WAF | Filters malicious API requests and applies rate limiting | Web ACL and API association defined in Terraform; deployment/runtime unverified |
| API Gateway | Exposes application API endpoints | API resources defined in Terraform; deployment/runtime unverified |
| Lambda | Handles API requests and application logic | Function defined in Terraform; deployment/runtime unverified |
| DynamoDB | Stores task records and user-indexed data through UserSubIndex | Terraform definition exists |
| SQS | Buffers background jobs | Terraform definition exists |
| SQS DLQ | Holds messages exceeding the configured retry threshold | Terraform definition exists |
| Amazon ECR | Stores the worker container image | Terraform definition exists |
| ECS Fargate | Processes background jobs | Terraform service, task definition, and worker Security Group are configured; desired count is 0 and runtime behavior is unverified |
| Secrets Manager | Stores worker runtime configuration | Terraform definition exists |
| CloudWatch | Centralizes logs and infrastructure metrics | Log groups, dashboard, and configured metrics/alarms are defined in Terraform; runtime publication unverified |
| X-Ray | Supports distributed tracing | Lambda and API Gateway tracing are configured in Terraform; worker trace delivery is incomplete; end-to-end runtime verification is pending |

## 3. VPC Network Topology

The infrastructure uses a VPC with CIDR `10.20.0.0/16` across two Availability Zones.

### Subnet Allocation

| Subnet | CIDR | Purpose |
|---|---|---|
| Public AZ 1 | `10.20.1.0/24` | Public-facing infrastructure |
| Public AZ 2 | `10.20.2.0/24` | Public-facing infrastructure |
| Private AZ 1 | `10.20.11.0/24` | Private workload/network tier |
| Private AZ 2 | `10.20.12.0/24` | Private workload/network tier |

### Routing and Endpoints

- An Internet Gateway provides internet connectivity for the public route table.
- Private subnets use a separate route table.
- S3 and DynamoDB Gateway Endpoints are associated with the private route table.
- No NAT Gateway is configured.
- No paid Interface Endpoints are configured.

### Workload Placement

The ECS Fargate service in `terraform/ecs.tf` is configured to use the two public subnets across separate Availability Zones, with public IP assignment enabled. It is configured with `desired_count = 0`; no running task or runtime connectivity is claimed.

The worker Security Group is implemented in `terraform/ecs.tf`. It has no ingress rules and one egress rule: TCP 443 to `0.0.0.0/0`. This limits the worker's egress by protocol and port, but does not restrict its destinations to S3 or DynamoDB.

The S3 and DynamoDB Gateway Endpoints are associated only with the private route table. The ECS service is configured only for the public subnets, so it does not use those Gateway Endpoints; its configured network path is through the public route table and Internet Gateway. The private-subnet endpoint design applies to workloads placed in the private subnets. No AWS resources or running tasks are claimed from this local configuration.

## 4. Network ACL Policy Matrix

NACLs are stateless subnet-level controls. Both inbound and outbound traffic must be explicitly permitted.

The following matrix reflects the Terraform configuration in `terraform/network.tf`. It describes configured rules, not deployed or runtime-verified behavior.

| NACL | Direction | Protocol | Port range | Source / Destination |
|---|---|---|---|---|
| Public | Inbound | TCP | 1024–65535 | `0.0.0.0/0` (return traffic to public-subnet workloads) |
| Public | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Inbound | TCP | 1024–65535 | Each of the 26 S3/DynamoDB service CIDRs listed below |
| Private | Outbound | TCP | 443 | Each of the same 26 S3/DynamoDB service CIDRs listed below |

The private NACL rules are numbered 100–125 independently in each direction. The inbound rules allow TCP return packets from the listed service ranges to ephemeral destination ports; the outbound rules allow TCP HTTPS requests to those ranges. Because NACLs are stateless, the return rules are required. They also permit any matching inbound connection to those ephemeral ports; NACLs do not track connection state.

The 26 entries in each direction exceed AWS's default quota of 20. A quota increase to 40 entries per direction must be approved for the target account and Region before a future deployment. AWS documents a maximum of 40 per direction and notes that higher rule counts might affect network performance. No quota increase or deployment is claimed here.

The configured private service CIDRs are region-specific values for `us-east-1`; they must be verified/refreshed against AWS's published service ranges if the deployment Region or published ranges change. Network ACL rules cannot reference AWS-managed prefix lists.

| Rule number | Service CIDR (used as inbound source and outbound destination) |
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

**Security boundary:** the worker Security Group and public NACL limit the public-subnet worker to TCP 443 egress at the port level, but their destination is `0.0.0.0/0`. The private NACL's AWS-service CIDR restrictions apply only to resources in the private subnets; they do not restrict the worker's public-subnet traffic. Workload-level controls must be evaluated separately from subnet NACL rules.

Unmatched traffic is subject to the NACL's implicit deny behavior.

No private-NACL rules are defined for inbound HTTPS from the VPC, outbound ephemeral traffic, or other intra-VPC flows. Such traffic is denied unless a matching rule is added for an approved workload requirement.

## 5. Security Group Policy Matrix

The worker Security Group is defined in `terraform/ecs.tf`.

| Security Group | Direction | Protocol | Port | Source / Destination | Status |
|---|---|---|---|---|---|
| Worker SG | Inbound | None | None | No ingress rules | Configured in Terraform |
| Worker SG | Outbound | TCP | 443 | `0.0.0.0/0` | Configured in Terraform; destination is unrestricted |

This is locally configured infrastructure, not evidence that AWS created the Security Group or that a running task has been tested with it.

## 6. VPC Endpoint Policy Matrix

| Endpoint | Type | Associated route table | Purpose | Policy status |
|---|---|---|---|---|
| S3 | Gateway | Private route table | Private subnet access to S3 | No custom policy verified |
| DynamoDB | Gateway | Private route table | Private subnet access to DynamoDB | No custom policy verified |

The endpoints provide private routing to the supported AWS services without requiring a NAT Gateway.

A custom restrictive endpoint policy should only be documented after its actual Terraform configuration is verified.

## 7. Observability and Tracing

### CloudWatch

The current configuration includes:

- `/depi/dev/api` log group.
- `/depi/dev/worker` log group.
- Seven-day log retention.
- SQS main queue and DLQ depth metrics.
- DynamoDB consumed read/write capacity and throttling metrics.

API Gateway method metrics are enabled, and API Gateway 4xx/5xx and Lambda error alarms are configured in Terraform. The dashboard currently lacks API latency, Lambda error, and ECS health widgets. No live telemetry has been verified because the resources have not been deployed. ECS health monitoring remains outstanding.

### AWS X-Ray

The current IAM configuration includes:

- Lambda X-Ray write permissions.
- ECS worker X-Ray trace-submission permissions.

Lambda active tracing and API Gateway stage tracing are configured in Terraform. The worker code is instrumented and has X-Ray permissions, but the ECS task definition has no X-Ray daemon or collector container, so worker trace delivery is incomplete. End-to-end trace delivery has not been runtime-verified.

## 8. Implementation and Verification Status

| Deliverable | Status |
|---|---|
| Multi-AZ VPC and subnet configuration | Configured locally |
| Public and private route tables | Configured locally |
| S3 and DynamoDB Gateway Endpoints | Configured locally |
| Public and private NACL rules | Configured locally; private rule quota increase is required before deployment |
| Worker Security Group | Defined in `terraform/ecs.tf`; no ingress and TCP 443 egress to `0.0.0.0/0`; deployment/runtime behavior unverified |
| DynamoDB, SQS and DLQ | Configured locally |
| Secrets Manager runtime configuration | Configured locally |
| ECR worker image repository | Repository and `scan_on_push = true` are defined in Terraform; image availability and an actual image scan are unverified |
| CloudWatch log groups | Configured locally |
| SQS and DynamoDB dashboard widgets | Configured locally |
| API Gateway and Lambda monitoring | Method metrics and API 4xx/5xx and Lambda error alarms defined in Terraform; dashboard widgets absent and live telemetry unverified |
| ECS monitoring | Dashboard health widget and runtime health monitoring remain outstanding |
| Active X-Ray tracing | Lambda and API Gateway tracing configured; worker trace delivery incomplete; end-to-end runtime verification pending |
| WAF association with API Gateway | Configured in Terraform; deployment/runtime unverified |
| AWS deployment and runtime verification | Not performed |

## 9. Known Gaps and Verification Limitations

- Worker tasks are intended to run in public subnets with public IPs to avoid NAT Gateway costs.
- S3 and DynamoDB Gateway Endpoints are associated with the private route table only.
- The private NACL defines 26 rules per direction and requires an approved increase from the default quota of 20 to 40 entries per direction before deployment.
- The private NACL's service CIDRs apply to private-subnet workloads; the ECS worker is configured in public subnets and does not use the private Gateway Endpoints.
- The worker's X-Ray trace-delivery integration is incomplete.
- ECS task health dashboard integration remains pending.
- The worker's TCP 443 destination is unrestricted at the Security Group and public NACL layers; the private NACL's S3/DynamoDB allowlist does not apply to the public-subnet worker.

All statuses in this document refer to local Terraform configuration unless explicitly stated otherwise.

No AWS deployment, live traffic testing, runtime tracing validation, or production security verification is claimed.

The document must be updated after the other members complete their integration work and the team performs its permitted verification activities.
