# Secure-Cloud-Applications
DEPI Graduation Project - DevOps &amp; Compliance by Design (Cloud Security)

Cloud-native background task manager: Cognito, WAF, API Gateway, Lambda, DynamoDB,
SQS and an ECS Fargate worker, defined in Terraform. **Not yet deployed.**

- [Architecture](docs/architecture/microservice-architecture.md)
- [Deployment and troubleshooting](docs/operations/deployment-guide.md)
- [Project status](docs/capstone/project-status.md)
- [Security report (draft)](docs/capstone/final-app-security-report.md)

Tests: `pip install -r tests/requirements-dev.txt -r src/worker/requirements.txt pyyaml`, then `pytest`.
