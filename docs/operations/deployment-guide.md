# Deployment and troubleshooting

**Future procedure. The deployment and teardown commands below are not authorized
during this sprint. The project stays undeployed.** Do not run `terraform apply`,
push images, change AWS services or run `terraform destroy`.

Deployment stays on hold unless the team leader explicitly authorizes it. If that
ever happens, it creates billable resources and the leader decides who runs `apply`.
This procedure has never been executed.

## Before you start
- All CI checks pass on `main`.
- `feat/member1-ecs-worker-iam` is merged (ECS tasks cannot start without it).
- AWS profile `depi-team-3` and state bucket `depi-team-3-tfstate` exist.

## Steps
1. `python scripts/package_lambda.py`
2. `cd terraform && terraform init && terraform plan -out=tfplan`
3. Review the plan and cost (WAF, Config, Secrets Manager, alarms, Fargate), then `terraform apply tfplan`.
4. Build and push the image (tag must be new, tags are immutable):
   `docker build -t "<account>.dkr.ecr.us-east-1.amazonaws.com/depi/background-worker:<unique-tag>" .`
   then log in to ECR and `docker push` that tag. The repository name must match the
   ECS execution role policy (`depi/background-worker`).
   ECR tags are immutable: each later push needs a new tag (the commit SHA, as the
   disabled deployment workflow does). A tag such as `dev` can only be pushed once.
5. Check the ECR scan; stop on High or Critical findings.
6. Scale the worker service (names are defined in `terraform/worker.tf`) with `aws ecs update-service ... --desired-count 1`.
7. Create test users `usera`, `userb`, `auditor1` in Cognito (groups and departments are listed in `tests/api_security`).
8. Export `API_URL`, `CLIENT_ID`, `TEST_PASSWORD`; run `pytest tests/api_security -v`.
9. Save outputs and screenshots as evidence. Set desired count back to 0.

## Troubleshooting
| Symptom | Likely cause |
|---|---|
| `ResourceInitializationError` on ECS task | Execution role cannot read ECR, logs or the secret |
| `CannotPullContainerError` | Tag not pushed, or no outbound route |
| API 401 | Missing or expired ID token (send it without `Bearer`) |
| API 403 | Wrong group, another user's task, or WAF block |
| API 502 | Lambda import or response error; read `/aws/lambda/depi-dev-tasks-api` |
| Messages in DLQ | Worker failed three times; read `/depi/dev/worker` |
| NACL rule limit error | See the architecture known gaps |

## Teardown
`terraform destroy` only if the team leader explicitly authorizes it. It deletes data.
