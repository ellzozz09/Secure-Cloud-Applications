# API Security Test Report (Deliverable #7)

> **Status: TEST PLAN / TEMPLATE.** The result fields are empty on purpose. They will be filled after the API is deployed and the tests are executed.

## 1. Purpose

Show that the Tasks API blocks missing tokens, wrong roles, cross-user access, injection payloads and request floods.

## 2. Environment

| Item | Value |
|---|---|
| API | depi-dev-tasks-api, stage dev, region us-east-1 |
| Date of test | (write the date) |
| Tester | Member 3 |
| Tools | pytest (tests/api_security), curl, AWS WAF sampled requests, CloudWatch Logs |
| Test users | usera (standard-user, finance), userb (standard-user, hr), auditor1 (admin-auditor, finance) |

## 3. Test results

Result must be PASS or FAIL. Evidence = screenshot name or log line.

| ID | Test | Expected | Actual | Result | Evidence |
|---|---|---|---|---|---|
| T1 | No token | 401 |  |  |  |
| T2 | Garbage token | 401 |  |  |  |
| T3 | Tampered token | 401 |  |  |  |
| T4 | Standard user lists another user (?user_sub=) | 403 |  |  |  |
| T5 | User B reads user A's task | 403 |  |  |  |
| T6 | Owner reads own task | 200 |  |  |  |
| T7 | Auditor (same department) reads task | 200 |  |  |  |
| T8 | SQL injection text in title (9 payloads) | 400 or 403 |  |  |  |
| T9 | NoSQL operators ($ne, $gt, $where) | 400 or 403 |  |  |  |
| T10 | Body tries to set user_sub | 400 or 403 |  |  |  |
| T11 | Invalid task id | 400 or 403 |  |  |  |
| T12 | Burst of 600 requests | Some 403 (WAF) or 429 (throttling) |  |  |  |

Note: 400 means our Lambda code blocked the request. 403 means the WAF blocked it first. Both are correct. Write down which layer answered.

## 4. WAF rules (with Member 1 and Member 2)

| Rule | What it does | How we tested it | Result |
|---|---|---|---|
| AWS Managed Common Rule Set | Blocks common web attacks (OWASP-style) |  |  |
| AWS Managed Known Bad Inputs | Blocks known bad request patterns |  |  |
| AWS Managed SQLi Rule Set | Blocks SQL injection patterns | T8 |  |
| IP rate-based rule | Blocks one IP that sends too many requests | T12 |  |

Copy the exact rule names from `security.tf` (Member 1). Add a screenshot of WAF > Web ACL > Sampled requests that shows a BLOCK.

## 5. Findings and fixes

| ID | Finding | Severity | Fix | Status |
|---|---|---|---|---|
| F1 | (example) Missing security headers on responses | Low | Headers added in `respond()` | Fixed |

## 6. Conclusion

(Two or three sentences: which attacks were blocked, which layer blocked them, and what is still open.)
