# Secure Coding Checklist - Tasks API (Deliverable #3)

Owner: Member 3. Scope: `src/api/handler.py`, `src/api/validators.py`, Cognito and API Gateway settings in `compute.tf`. Every rule has a place where you can check it. Tick the Status column when you have the evidence.

| # | Rule | How our code follows the rule | How to check (evidence) | Status |
|---|---|---|---|---|
| 1 | Authenticate every request | All 3 API methods use the Cognito authorizer. Lambda also returns 401 if the token claims are missing. | Live test: no token, bad token and tampered token all give 401. | [ ] |
| 2 | Take identity from the token, never from the body | `user_sub` and `department` come from the verified claims. A body with `user_sub` is rejected. | Unit test `test_body_cannot_set_user_sub`. | [ ] |
| 3 | Check permissions on the server (RBAC + ABAC) | Groups `standard-user` / `admin-auditor`. `can_read_task()` allows the owner, or an auditor of the same department. | Live test: user B reading user A's task gives 403. | [ ] |
| 4 | Validate all input with an allow-list | Type, length and allowed characters are checked. Unknown fields and unknown query parameters are rejected (400). | Unit tests for bad titles, bodies, priorities, task ids. | [ ] |
| 5 | Never build queries or commands from user text | DynamoDB `Key().eq()` keeps values separate from the query. No SQL, no `os.system`, no `subprocess`, no `eval`. | Bandit report shows no issues. Code review. | [ ] |
| 6 | Safe error messages | The client gets a short message and a request id. Stack traces stay in CloudWatch Logs. | Unit test `test_unexpected_error_hides_details`. | [ ] |
| 7 | Do not log secrets or tokens | Logs contain only request id, task id and user sub. Never the token or the body. | Read the Lambda log group after a test. | [ ] |
| 8 | No secrets in code | Table name and queue URL come from environment variables set by Terraform. | Gitleaks passes in CI. | [ ] |
| 9 | Least privilege | The code only uses GetItem, PutItem, Query, UpdateItem and SendMessage. It never needs Scan or Delete. | IAM matrix of Member 1 (Deliverable #8). | [ ] |
| 10 | Limit size and rate | Body maximum 4 KB. API Gateway throttling 10 req/s. WAF rate rule per IP. | Burst test in the API Security Test Report. | [ ] |
| 11 | Security headers on responses | Cache-Control no-store, X-Content-Type-Options nosniff, Content-Security-Policy, HSTS. | `curl -i` on any route. | [ ] |
| 12 | Pinned and scanned dependencies | `requirements.txt` has exact versions. `pip-audit` runs in CI. | pip-audit output: no known vulnerabilities. | [ ] |
| 13 | Static analysis | Bandit runs on `src/api` in CI. | Bandit output: no issues. | [ ] |
| 14 | Short-lived tokens, users cannot edit their department | ID and access tokens live 30 minutes. The app client cannot write `custom:department`. | `terraform plan` shows the client settings. | [ ] |
| 15 | Fail closed | Missing claims: 401. Unknown role: 403. Unknown route: 404. Unexpected error: 500 with a generic message. | Unit tests for these cases. | [ ] |
