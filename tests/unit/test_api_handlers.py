"""Unit tests for src/api (Member 3). They run on your laptop with moto
(a fake AWS), so they need NO AWS account and cost nothing.

Run:  pytest tests/unit/test_api_handlers.py -v
"""
import json
import sys
from pathlib import Path
from types import SimpleNamespace

import boto3
import pytest
from botocore.exceptions import ClientError
from moto import mock_aws

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "src" / "api"))

import handler  # noqa: E402
import validators  # noqa: E402

TABLE = "depi-dev-tasks-table"
QUEUE = "depi-dev-tasks-queue"

SUB_A = "11111111-1111-4111-8111-111111111111"
SUB_B = "22222222-2222-4222-8222-222222222222"
SUB_AUDITOR_FIN = "33333333-3333-4333-8333-333333333333"
SUB_AUDITOR_HR = "44444444-4444-4444-8444-444444444444"

# Token claims, exactly like API Gateway passes them to Lambda.
USER_A = {"sub": SUB_A, "cognito:groups": "[standard-user]", "custom:department": "finance"}
USER_B = {"sub": SUB_B, "cognito:groups": "[standard-user]", "custom:department": "hr"}
AUDITOR_FIN = {"sub": SUB_AUDITOR_FIN, "cognito:groups": ["admin-auditor"], "custom:department": "finance"}
AUDITOR_HR = {"sub": SUB_AUDITOR_HR, "cognito:groups": "admin-auditor", "custom:department": "hr"}
NO_GROUP = {"sub": "55555555-5555-4555-8555-555555555555", "custom:department": "finance"}


class FakeContext:
    aws_request_id = "test-request-id"


def make_event(method, resource, claims=None, body=None, path_params=None, query=None):
    event = {
        "httpMethod": method,
        "resource": resource,
        "path": resource,
        "pathParameters": path_params,
        "queryStringParameters": query,
        "body": json.dumps(body) if isinstance(body, (dict, list)) else body,
        "isBase64Encoded": False,
        "requestContext": {"requestId": "abc"},
    }
    if claims is not None:
        event["requestContext"]["authorizer"] = {"claims": claims}
    return event


def call(event):
    response = handler.lambda_handler(event, FakeContext())
    return response["statusCode"], json.loads(response["body"]), response


@pytest.fixture
def aws(monkeypatch):
    for key, value in {
        "AWS_ACCESS_KEY_ID": "testing",
        "AWS_SECRET_ACCESS_KEY": "testing",
        "AWS_DEFAULT_REGION": "us-east-1",
    }.items():
        monkeypatch.setenv(key, value)
    with mock_aws():
        ddb = boto3.resource("dynamodb")
        table = ddb.create_table(
            TableName=TABLE,
            KeySchema=[{"AttributeName": "task_id", "KeyType": "HASH"}],
            AttributeDefinitions=[
                {"AttributeName": "task_id", "AttributeType": "S"},
                {"AttributeName": "user_sub", "AttributeType": "S"},
                {"AttributeName": "created_at", "AttributeType": "S"},
            ],
            GlobalSecondaryIndexes=[
                {
                    "IndexName": "UserSubIndex",
                    "KeySchema": [
                        {"AttributeName": "user_sub", "KeyType": "HASH"},
                        {"AttributeName": "created_at", "KeyType": "RANGE"},
                    ],
                    "Projection": {"ProjectionType": "ALL"},
                }
            ],
            BillingMode="PAY_PER_REQUEST",
        )
        sqs = boto3.client("sqs")
        queue_url = sqs.create_queue(QueueName=QUEUE)["QueueUrl"]
        monkeypatch.setenv("TABLE_NAME", TABLE)
        monkeypatch.setenv("QUEUE_URL", queue_url)
        monkeypatch.setenv("USER_INDEX_NAME", "UserSubIndex")
        handler._table = None  # forget cached clients from earlier tests
        handler._sqs = None
        yield SimpleNamespace(table=table, sqs=sqs, queue_url=queue_url)


def create(claims, title="Backup the report"):
    status, body, _ = call(make_event("POST", "/tasks", claims, {"title": title}))
    assert status == 201
    return body["task"]


# ------------------------------------------------------------- POST /tasks
def test_create_task_saves_item_and_sends_job(aws):
    status, body, response = call(
        make_event("POST", "/tasks", USER_A, {"title": "Backup the report", "priority": "high"})
    )
    assert status == 201
    task = body["task"]
    assert task["status"] == "PENDING"
    assert task["user_sub"] == SUB_A  # stamped from the token
    assert task["department"] == "finance"
    assert aws.table.get_item(Key={"task_id": task["task_id"]})["Item"]["priority"] == "high"

    messages = aws.sqs.receive_message(QueueUrl=aws.queue_url, MaxNumberOfMessages=1)["Messages"]
    assert json.loads(messages[0]["Body"])["task_id"] == task["task_id"]
    assert response["headers"]["X-Content-Type-Options"] == "nosniff"


def test_body_cannot_set_user_sub(aws):
    status, _, _ = call(
        make_event("POST", "/tasks", USER_A, {"title": "x", "user_sub": SUB_B})
    )
    assert status == 400


@pytest.mark.parametrize(
    "title",
    [
        "' OR '1'='1",
        "admin'; DROP TABLE tasks;--",
        "1; cat /etc/passwd",
        "$(whoami)",
        "`id`",
        "| ls -la",
        "&& curl http://evil.example",
        "<script>alert(1)</script>",
        "../../etc/passwd",
        {"$ne": None},
        {"$gt": ""},
        ["a"],
        123,
        "x" * 101,
        "",
    ],
)
def test_bad_title_is_rejected(aws, title):
    status, _, _ = call(make_event("POST", "/tasks", USER_A, {"title": title}))
    assert status == 400


@pytest.mark.parametrize("raw_body", [None, "", "not json", "[1,2]", '{"title":', "x" * 5000])
def test_bad_body_is_rejected(aws, raw_body):
    status, _, _ = call(make_event("POST", "/tasks", USER_A, raw_body))
    assert status == 400


def test_bad_priority_is_rejected(aws):
    status, _, _ = call(make_event("POST", "/tasks", USER_A, {"title": "ok", "priority": "urgent"}))
    assert status == 400


def test_failed_queue_marks_task_failed(aws, monkeypatch):
    class BrokenSqs:
        def send_message(self, **kwargs):
            raise ClientError({"Error": {"Code": "AccessDenied", "Message": "no"}}, "SendMessage")

    monkeypatch.setattr(handler, "get_sqs", lambda: BrokenSqs())
    status, _, _ = call(make_event("POST", "/tasks", USER_A, {"title": "will fail"}))
    assert status == 500
    items = aws.table.scan()["Items"]
    assert items[0]["status"] == "FAILED"


# ----------------------------------------------------------------- GET /tasks
def test_list_returns_only_my_tasks(aws):
    create(USER_A, "A one")
    create(USER_A, "A two")
    create(USER_B, "B one")
    status, body, _ = call(make_event("GET", "/tasks", USER_A))
    assert status == 200
    assert body["count"] == 2
    assert {t["user_sub"] for t in body["tasks"]} == {SUB_A}


def test_standard_user_cannot_list_other_user(aws):
    status, _, _ = call(make_event("GET", "/tasks", USER_A, query={"user_sub": SUB_B}))
    assert status == 403


def test_auditor_lists_same_department_only(aws):
    create(USER_A, "finance task")
    create(USER_B, "hr task")
    ok, body, _ = call(make_event("GET", "/tasks", AUDITOR_FIN, query={"user_sub": SUB_A}))
    assert ok == 200 and body["count"] == 1
    other, body2, _ = call(make_event("GET", "/tasks", AUDITOR_FIN, query={"user_sub": SUB_B}))
    assert other == 200 and body2["count"] == 0  # different department -> nothing


def test_unknown_query_parameter_is_rejected(aws):
    status, _, _ = call(make_event("GET", "/tasks", USER_A, query={"limit": "1000"}))
    assert status == 400


# ----------------------------------------------------------- GET /tasks/{id}
def test_owner_can_read_own_task(aws):
    task = create(USER_A)
    status, body, _ = call(
        make_event("GET", "/tasks/{taskId}", USER_A, path_params={"taskId": task["task_id"]})
    )
    assert status == 200 and body["task"]["task_id"] == task["task_id"]


def test_other_user_gets_403(aws):
    task = create(USER_A)
    status, _, _ = call(
        make_event("GET", "/tasks/{taskId}", USER_B, path_params={"taskId": task["task_id"]})
    )
    assert status == 403


def test_auditor_same_department_ok_other_department_403(aws):
    task = create(USER_A)
    event = lambda claims: make_event(  # noqa: E731
        "GET", "/tasks/{taskId}", claims, path_params={"taskId": task["task_id"]}
    )
    assert call(event(AUDITOR_FIN))[0] == 200
    assert call(event(AUDITOR_HR))[0] == 403


def test_missing_task_is_404(aws):
    status, _, _ = call(
        make_event(
            "GET", "/tasks/{taskId}", USER_A,
            path_params={"taskId": "99999999-9999-4999-8999-999999999999"},
        )
    )
    assert status == 404


@pytest.mark.parametrize("task_id", ["abc", "../../etc/passwd", "' OR 1=1", "1" * 36, None])
def test_bad_task_id_is_400(aws, task_id):
    status, _, _ = call(
        make_event("GET", "/tasks/{taskId}", USER_A, path_params={"taskId": task_id})
    )
    assert status == 400


# --------------------------------------------------------- identity / routes
def test_missing_claims_is_401(aws):
    assert call(make_event("GET", "/tasks", claims=None))[0] == 401
    assert call(make_event("GET", "/tasks", claims={}))[0] == 401


def test_user_without_group_is_403(aws):
    assert call(make_event("GET", "/tasks", NO_GROUP))[0] == 403


def test_unknown_route_is_404(aws):
    assert call(make_event("DELETE", "/tasks", USER_A))[0] == 404


def test_unexpected_error_hides_details(aws, monkeypatch):
    def boom():
        raise RuntimeError("secret internal detail")

    monkeypatch.setattr(handler, "get_table", boom)
    status, body, _ = call(make_event("GET", "/tasks", USER_A))
    assert status == 500
    assert "secret" not in json.dumps(body)


# ------------------------------------------------------------ small helpers
def test_parse_groups_formats():
    assert validators.parse_groups("[admin-auditor standard-user]") == {"admin-auditor", "standard-user"}
    assert validators.parse_groups("a,b") == {"a", "b"}
    assert validators.parse_groups(["x"]) == {"x"}
    assert validators.parse_groups(None) == frozenset()


def test_text_with_newline_is_rejected():
    with pytest.raises(validators.ValidationError):
        validators.validate_new_task({"title": "ok\n; ls"})
