# Application Incident Response Playbook (Deliverable #13)

## 1. Purpose and scope

This playbook explains what the team does when the Tasks application is attacked or misused. It covers the API (Cognito, WAF, API Gateway, Lambda). Everything runs in AWS region us-east-1.

## 2. Team roles

| Role | Who | Duty during an incident |
|---|---|---|
| Incident lead | Member 1 | Decides actions, changes IAM and WAF, runs Terraform if needed. |
| API and identity | Member 3 | Cognito users, tokens, Lambda and API logs. |
| Infrastructure | Member 2 | CloudWatch alarms, DynamoDB, SQS and backups. |
| Container | Member 4 | Worker tasks and DLQ. |
| Pipeline and notes | Member 5 | Writes the timeline and informs the instructor. |

## 3. Severity levels

| Level | Example | Start containment within |
|---|---|---|
| High | Stolen token or account in use; data of another user was read; attack still running | 15 minutes |
| Medium | Many injection attempts blocked; flood slowing the API | 1 hour |
| Low | A few blocked requests, no sign of success | Next working day |

## 4. Phase 1 - Detect

Signals to watch (Member 2 dashboard and alarms):

- API Gateway 4XXError or 5XXError goes up suddenly.
- WAF BlockedRequests goes up.
- Lambda Errors or Throttles go up.
- Log lines with `access_denied` in the Lambda log group.
- Many tasks with status FAILED, or messages in the DLQ.

Ask Member 2 to create alarms for: API 4XXError, WAF BlockedRequests and Lambda Errors. To investigate, open CloudWatch > Logs Insights, choose the log group `/depi/dev/api` and run:

```
fields @timestamp, ip, httpMethod, resourcePath, status, sub
| filter status >= 400
| stats count(*) as hits by ip, status
| sort hits desc
| limit 20
```

To see everything one user did (replace the sub):

```
fields @timestamp, ip, httpMethod, resourcePath, status
| filter sub = "USER-SUB-HERE"
| sort @timestamp desc
| limit 100
```

## 5. Phase 2 - Contain

Set these variables first:

```bash
export AWS_PROFILE=depi-team-3 AWS_DEFAULT_REGION=us-east-1
export POOL_ID=$(terraform output -raw cognito_user_pool_id)
```

### Scenario A - a user account or token is stolen

1. Disable the user so he cannot log in again:

```bash
aws cognito-idp admin-disable-user --user-pool-id "$POOL_ID" --username USERNAME
```

2. Cancel his refresh tokens (he cannot get new tokens):

```bash
aws cognito-idp admin-user-global-sign-out --user-pool-id "$POOL_ID" --username USERNAME
```

> **Warning:** An ID token that was already issued stays valid until it expires (30 minutes in our setup). So also block the attacker's IP in the WAF (below) and check the logs for what the token did.

3. If the user was an auditor, remove the role as well:

```bash
aws cognito-idp admin-remove-user-from-group --user-pool-id "$POOL_ID" \
  --username USERNAME --group-name admin-auditor
```

### Scenario B - injection attempts or a flood of requests

1. Find the attacker IP with the Logs Insights query in Phase 1.
2. Ask Member 1 to add the IP to the WAF block list (an IP set that Member 1 created):

```bash
aws wafv2 list-ip-sets --scope REGIONAL
aws wafv2 get-ip-set --scope REGIONAL --name depi-dev-blocked-ips --id IP-SET-ID
# copy the LockToken from the output, then:
aws wafv2 update-ip-set --scope REGIONAL --name depi-dev-blocked-ips --id IP-SET-ID \
  --lock-token LOCK-TOKEN --addresses 203.0.113.10/32
```

> **Warning:** `--addresses` REPLACES the whole list. Include the IPs that are already blocked.

### Emergency kill switch (last resort)

Stops every call to the API Lambda. Use it if data is being read or changed and you cannot stop it any other way:

```bash
aws lambda put-function-concurrency --function-name depi-dev-tasks-api \
  --reserved-concurrent-executions 0
```

To switch the API on again:

```bash
aws lambda delete-function-concurrency --function-name depi-dev-tasks-api
```

### If AWS credentials of a role may be stolen (Member 1 only)

Save this as `revoke.json` (use the current UTC time) and attach it to the role. It cancels every session that was created before that time:

```
{"Version": "2012-10-17",
 "Statement": [{"Effect": "Deny", "Action": "*", "Resource": "*",
   "Condition": {"DateLessThan": {"aws:TokenIssueTime": "2026-12-01T10:00:00Z"}}}]}
```

```bash
aws iam put-role-policy --role-name depi-dev-lambda-api-role \
  --policy-name RevokeOlderSessions --policy-document file://revoke.json
```

This change is made outside Terraform. Write it in the incident log and remove it after the incident with `aws iam delete-role-policy`.

## 6. Phase 3 - Eradicate

- Find the cause: which request, which user, which weakness (use the logs).
- Fix the code or the setting. Add a unit test that fails before the fix and passes after it.
- Open a pull request. After review, the pipeline deploys the fix.
- Reset the password of every affected user: `aws cognito-idp admin-reset-user-password`.
- Check DynamoDB for tasks that were created or changed by the attacker.

## 7. Phase 4 - Recover

- Switch the API on again (delete the kill switch) and enable the user again: `admin-enable-user`.
- Run the live security tests (`pytest tests/api_security`) to prove that the API works and is safe.
- If data was damaged, restore it with DynamoDB point-in-time recovery or AWS Backup (Member 2).
- Watch the dashboard for 24 hours.

## 8. Phase 5 - Lessons learned

Within 3 days write: what happened, what worked, what did not, and what we change. Fill one row in the incident log for every incident:

| Time (UTC) | What we saw | What we did | Who | Result |
|---|---|---|---|---|
|  |  |  |  |  |

## 9. Emergency changes outside Terraform: approval and reconciliation

Containment sometimes needs a manual change in AWS (for example an IAM deny policy, a WAF IP block, or the Lambda kill switch). These changes are temporary and must be controlled.

### Approval
- The Incident lead (Member 1) must approve every manual change BEFORE it is made. Approval can be a chat message.
- Only Member 1, or a person he names in the incident log, runs the change.
- Write in the incident log: time (UTC), who approved, who ran it, the exact command, and the reason.
- Make only the smallest change that stops the attack. Never run `terraform apply` during the incident.

### Reconciliation (within 24 hours after the incident)
1. List every manual change from the incident log.
2. Run `terraform plan` in the `terraform/` folder. Manual changes can show as differences (drift).
3. For each change choose one: (a) remove the temporary change (`aws iam delete-role-policy`, `aws lambda delete-function-concurrency`), or (b) keep it permanently by writing it in Terraform through a pull request.
4. Member 1 reviews the plan and is the only one who runs `terraform apply`.
5. Close the incident only when `terraform plan` shows no unexpected changes. Record the result in the incident log.
