<<<<<<< HEAD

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
    WAF[AWS WAF Web ACL]
    APIGW[API Gateway]
    Lambda[Lambda API Handler]
    DDB[(DynamoDB Tasks Table)]
    SQS[SQS Tasks Queue]
    DLQ[SQS Dead-Letter Queue]
    ECS[ECS Fargate Worker]
    Secrets[Secrets Manager]
    CW[CloudWatch Logs and Dashboard]
    XR[AWS X-Ray]

    Client --> WAF
    WAF --> APIGW
    APIGW --> Lambda
    Lambda --> DDB
    Lambda --> SQS
    ECS -->|Polls for messages| SQS
    ECS --> DDB
    SQS --> DLQ
    Secrets -->|Provides runtime configuration| ECS

    Lambda -. logs and metrics .-> CW
    ECS -. logs and metrics .-> CW
    Lambda -. tracing .-> XR
    ECS -. tracing .-> XR
```

### Component Responsibilities

| Component | Responsibility | Current status |
|---|---|---|
| AWS WAF | Filters malicious API requests and applies rate limiting | Terraform definition exists; API association pending |
| API Gateway | Exposes application API endpoints | Pending Member 3 |
| Lambda | Handles API requests and application logic | IAM role exists; function pending |
| DynamoDB | Stores task records and user-indexed data | Terraform definition exists |
| SQS | Buffers background jobs | Terraform definition exists |
| SQS DLQ | Holds messages that exceed retry limits | Terraform definition exists |
| ECS Fargate | Processes background jobs | IAM roles exist; runtime integration pending |
| Secrets Manager | Stores worker runtime configuration | Terraform definition exists |
| CloudWatch | Centralizes logs and infrastructure metrics | Log groups and partial dashboard exist |
| X-Ray | Supports distributed tracing | IAM permissions exist; active tracing pending |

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

The intended ECS worker placement and connectivity must follow the approved project architecture and the final Security Group configuration.

### Workload Placement

The ECS Fargate worker is intended to run across the two public subnets
in separate Availability Zones, with public IP assignment enabled.
Its Security Group must have no inbound rules and allow outbound TCP 443 only.

Private subnets are associated with the route table containing the S3
and DynamoDB Gateway Endpoints.

## 4. Network ACL Policy Matrix

NACLs are stateless subnet-level controls. Both inbound and outbound traffic must be explicitly permitted.

The following matrix reflects the configured private NACL rules and the public NACL rules currently present in `terraform/network.tf`.

| NACL | Direction | Protocol | Port range | Source / Destination |
|---|---|---|---|---|
| Public | Inbound | TCP | 1024–65535 | `0.0.0.0/0` |
| Public | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Inbound | TCP | 443 | `10.20.0.0/16` |
| Private | Inbound | TCP | 1024–65535 | `0.0.0.0/0` |
| Private | Outbound | TCP | 443 | `0.0.0.0/0` |
| Private | Outbound | TCP | 1024–65535 | `10.20.0.0/16` |

**Important security note:** These are the explicitly configured allow rules, not a claim that the NACLs implement narrowly scoped application-level access. NACLs are stateless, and the ephemeral-port rules are broad. Workload-level restrictions must be enforced using Security Groups.

Unmatched traffic is subject to the NACL's implicit deny behavior.

## 5. Security Group Policy Matrix

The implementation plan assigns the worker Security Group to Member 1.

| Security Group | Direction | Protocol | Port | Source / Destination | Status |
|---|---|---|---|---|---|
| Worker SG | Inbound | None | None | No inbound rules | Planned |
| Worker SG | Outbound | TCP | 443 | `0.0.0.0/0` | Planned |

The current Terraform resource inventory does not contain an `aws_security_group` resource. Therefore, the worker Security Group policy is documented as a requirement, not as an implemented control.

Member 1 is responsible for implementing the worker Security Group. Until the corresponding Terraform resource is present and verified, this policy remains a requirement rather than an implemented control.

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

API Gateway latency, Lambda errors, and ECS task health widgets remain pending integration with the corresponding application resources.

### AWS X-Ray

The current IAM configuration includes:

- Lambda X-Ray write permissions.
- ECS worker X-Ray trace-submission permissions.

IAM permissions alone do not enable active tracing. Runtime tracing configuration and end-to-end trace verification remain pending.

## 8. Implementation and Verification Status

| Deliverable | Status |
|---|---|
| Multi-AZ VPC and subnet configuration | Configured locally |
| Public and private route tables | Configured locally |
| S3 and DynamoDB Gateway Endpoints | Configured locally |
| Public and private NACL rules | Configured locally |
| Worker Security Group | Pending Member 1 |
| DynamoDB, SQS and DLQ | Configured locally |
| Secrets Manager runtime configuration | Configured locally |
| CloudWatch log groups | Configured locally |
| SQS and DynamoDB dashboard widgets | Configured locally |
| API Gateway and Lambda monitoring | Pending Member 3 |
| ECS monitoring | Pending Member 4 |
| Active X-Ray tracing | Pending runtime integration |
| WAF association with API Gateway | Pending Members 1 and 3 |
| AWS deployment and runtime verification | Not performed |

## 9. Verification Limitations

All statuses in this document refer to the local Terraform configuration unless explicitly stated otherwise.

No AWS deployment, live traffic testing, runtime tracing validation, or production security verification is claimed.

The document must be updated after the other members complete their integration work and the team performs its permitted verification activities.
=======
# Microservice architecture and network policy

Describes the Terraform design. Nothing here has been deployed or verified in AWS.

```mermaid
flowchart LR
  U[Client] -->|sign in| C[Cognito]
  U -->|HTTPS + ID token| W[AWS WAF] --> G[API Gateway] --> L[Lambda: Tasks API]
  L --> D[(DynamoDB + UserSubIndex)]
  L --> Q[SQS queue]
  Q -->|3 failed receives| X[Dead-letter queue]
  subgraph VPC [VPC, two availability zones]
    E[ECS Fargate worker]
  end
  Q --> E --> D
  R[ECR] --> E
  S[Secrets Manager] --> E
  L & E & G --> M[CloudWatch logs, alarms]
```

## Network policy matrix

| Control | Inbound | Outbound |
|---|---|---|
| `depi-dev-worker-sg` | None | TCP 443 |
| Public NACL | TCP 443, 1024-65535 | TCP 443, 1024-65535 |
| Private NACL | VPC and S3/DynamoDB ranges | VPC and S3/DynamoDB ranges |
| S3 and DynamoDB gateway endpoints | Private route table only | Default endpoint policy |

## Known gaps
- Worker tasks run in public subnets with public IPs to avoid NAT cost.
- Gateway endpoints are not attached to the public route table.
- The private NACL may exceed the 20-rules-per-direction default quota.
- The worker's X-Ray SDK has no daemon sidecar, so worker traces are not delivered.
- No ECS task health or API widgets on the dashboard yet.
>>>>>>> origin/main
