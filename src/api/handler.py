"""Lambda handler for the Tasks API (Member 3).

Routes (API Gateway REST API, Lambda proxy integration):
    POST /tasks            create a task, save it in DynamoDB, send a job to SQS
    GET  /tasks            list MY tasks (auditors may add ?user_sub=...)
    GET  /tasks/{taskId}   read one task (owner, or auditor of same department)
"""
import json
import logging
import os
import uuid
from datetime import datetime, timezone

import boto3
from boto3.dynamodb.conditions import Key
from botocore.exceptions import ClientError

import validators

logger = logging.getLogger()
logger.setLevel(os.environ.get("LOG_LEVEL", "INFO"))

MAX_LIST_ITEMS = 50

_table = None
_sqs = None


def get_table():
    global _table
    if _table is None:
        _table = boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"])
    return _table


def get_sqs():
    global _sqs
    if _sqs is None:
        _sqs = boto3.client("sqs")
    return _sqs


# ------------------------------------------------------------------ responses
SECURITY_HEADERS = {
    "Content-Type": "application/json",
    "Cache-Control": "no-store",
    "X-Content-Type-Options": "nosniff",
    "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
    "Strict-Transport-Security": "max-age=31536000; includeSubDomains",
}


def respond(status, body):
    return {
        "statusCode": status,
        "headers": SECURITY_HEADERS,
        "body": json.dumps(body, default=str),
    }


def error(status, message, request_id):
    return respond(status, {"error": message, "request_id": request_id})


# ------------------------------------------------------------------- handlers
def create_task(event, caller, request_id):
    data = validators.parse_body(event.get("body"))
    clean = validators.validate_new_task(data)

    now = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
    item = {
        "task_id": str(uuid.uuid4()),
        "user_sub": caller.sub,  # from the verified token, NOT from the body
        "department": caller.department or "unassigned",
        "title": clean["title"],
        "description": clean["description"],
        "priority": clean["priority"],
        "status": "PENDING",
        "created_at": now,
        "updated_at": now,
    }
    get_table().put_item(
        Item=item, ConditionExpression="attribute_not_exists(task_id)"
    )

    job = {
        "task_id": item["task_id"],
        "user_sub": item["user_sub"],
        "title": item["title"],
        "created_at": item["created_at"],
    }
    try:
        get_sqs().send_message(
            QueueUrl=os.environ["QUEUE_URL"], MessageBody=json.dumps(job)
        )
    except ClientError:
        logger.exception("sqs_send_failed request_id=%s", request_id)
        get_table().update_item(
            Key={"task_id": item["task_id"]},
            UpdateExpression="SET #s = :failed, updated_at = :now",
            ExpressionAttributeNames={"#s": "status"},
            ExpressionAttributeValues={":failed": "FAILED", ":now": now},
        )
        return error(500, "The task could not be queued", request_id)

    logger.info("task_created request_id=%s task_id=%s", request_id, item["task_id"])
    return respond(201, {"task": item})


def list_tasks(event, caller, request_id):
    params = validators.parse_query_params(event.get("queryStringParameters"))
    target_sub = params.get("user_sub", caller.sub)
    if target_sub != caller.sub and not caller.is_admin:
        return error(403, "Forbidden", request_id)

    result = get_table().query(
        IndexName=os.environ.get("USER_INDEX_NAME", "UserSubIndex"),
        KeyConditionExpression=Key("user_sub").eq(target_sub),
        ScanIndexForward=False,  # newest first
        Limit=MAX_LIST_ITEMS,
    )
    items = result.get("Items", [])
    if target_sub != caller.sub:  # auditor: keep only same-department tasks
        items = [i for i in items if validators.can_read_task(caller, i)]
    return respond(200, {"tasks": items, "count": len(items)})


def get_task(event, caller, request_id):
    path_params = event.get("pathParameters") or {}
    task_id = validators.validate_task_id(path_params.get("taskId"))

    item = get_table().get_item(Key={"task_id": task_id}).get("Item")
    if item is None:
        return error(404, "Task not found", request_id)
    if not validators.can_read_task(caller, item):
        logger.warning(
            "access_denied request_id=%s caller=%s task_id=%s",
            request_id, caller.sub, task_id,
        )
        return error(403, "Forbidden", request_id)
    return respond(200, {"task": item})


ROUTES = {
    ("POST", "/tasks"): create_task,
    ("GET", "/tasks"): list_tasks,
    ("GET", "/tasks/{taskId}"): get_task,
}


def lambda_handler(event, context):
    request_id = getattr(context, "aws_request_id", "local")
    try:
        caller = validators.build_caller(event)
        if caller is None:
            return error(401, "Unauthorized", request_id)
        if not caller.has_valid_role:
            return error(403, "Forbidden", request_id)

        route = ROUTES.get((event.get("httpMethod"), event.get("resource")))
        if route is None:
            return error(404, "Not found", request_id)
        return route(event, caller, request_id)
    except validators.ValidationError as exc:
        logger.info("validation_failed request_id=%s reason=%s", request_id, exc)
        return error(400, str(exc), request_id)
    except Exception:  # never show internal details to the client
        logger.exception("unhandled_error request_id=%s", request_id)
        return error(500, "Internal server error", request_id)
