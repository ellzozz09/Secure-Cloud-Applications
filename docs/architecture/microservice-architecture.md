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
