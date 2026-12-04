"""Input validation and access-control helpers for the Tasks API (Member 3).

Three simple rules:
1. Never trust anything that comes from the client.
2. Allow only what we expect (allow-list). Reject everything else with 400.
3. Identity (sub, department, groups) comes ONLY from the verified Cognito token.
"""
import json
import re
import uuid
from dataclasses import dataclass

MAX_BODY_BYTES = 4096
TITLE_MAX = 100
DESCRIPTION_MAX = 500
PRIORITIES = ("low", "medium", "high")
ALLOWED_BODY_FIELDS = {"title", "description", "priority"}
ALLOWED_QUERY_PARAMS = {"user_sub"}

ADMIN_GROUP = "admin-auditor"
USER_GROUP = "standard-user"

# Allow-list: letters, numbers, space and a few safe punctuation marks.
# Characters such as ' " ; $ { } | & ` < > = / \ are NOT allowed.
SAFE_TEXT = re.compile(r"[A-Za-z0-9 .,_:()!?#-]+")


class ValidationError(Exception):
    """The request is not valid. The API answers with HTTP 400."""


# ---------------------------------------------------------------- body checks
def parse_body(raw_body):
    """Turn the raw request body (a string) into a Python dict."""
    if raw_body is None or raw_body == "":
        raise ValidationError("Request body is required")
    if not isinstance(raw_body, str) or len(raw_body.encode("utf-8")) > MAX_BODY_BYTES:
        raise ValidationError("Request body is too large")
    try:
        data = json.loads(raw_body)
    except ValueError:
        raise ValidationError("Request body must be valid JSON") from None
    if not isinstance(data, dict):
        raise ValidationError("Request body must be a JSON object")
    return data


def _clean_text(name, value, max_len, required):
    if value is None:
        if required:
            raise ValidationError(f"{name} is required")
        return ""
    if not isinstance(value, str):
        raise ValidationError(f"{name} must be a string")
    value = value.strip()
    if required and not value:
        raise ValidationError(f"{name} is required")
    if len(value) > max_len:
        raise ValidationError(f"{name} is too long (maximum {max_len} characters)")
    if value and not SAFE_TEXT.fullmatch(value):
        raise ValidationError(f"{name} contains characters that are not allowed")
    return value


def validate_new_task(data):
    """Check the body of POST /tasks and return a clean dict."""
    unknown = set(data) - ALLOWED_BODY_FIELDS
    if unknown:
        raise ValidationError("Request body contains unknown fields")
    title = _clean_text("title", data.get("title"), TITLE_MAX, required=True)
    description = _clean_text(
        "description", data.get("description"), DESCRIPTION_MAX, required=False
    )
    priority = data.get("priority", "medium")
    if priority not in PRIORITIES:  # also rejects dicts/lists like {"$ne": 1}
        raise ValidationError("priority must be one of: low, medium, high")
    return {"title": title, "description": description, "priority": priority}


# ------------------------------------------------------- path / query checks
def _check_uuid(name, value):
    try:
        parsed = uuid.UUID(str(value))
    except ValueError:
        raise ValidationError(f"{name} must be a valid UUID") from None
    if str(parsed) != str(value).lower():
        raise ValidationError(f"{name} must be a valid UUID")
    return str(parsed)


def validate_task_id(value):
    return _check_uuid("taskId", value)


def parse_query_params(query):
    """Only `user_sub` is allowed (used by auditors)."""
    query = query or {}
    if set(query) - ALLOWED_QUERY_PARAMS:
        raise ValidationError("Unknown query parameter")
    result = {}
    if "user_sub" in query:
        result["user_sub"] = _check_uuid("user_sub", query["user_sub"])
    return result


# ------------------------------------------------------ identity and ABAC
@dataclass(frozen=True)
class Caller:
    """Who is calling. Built ONLY from the verified token claims."""

    sub: str
    department: str
    groups: frozenset

    @property
    def is_admin(self):
        return ADMIN_GROUP in self.groups

    @property
    def is_standard_user(self):
        return USER_GROUP in self.groups

    @property
    def has_valid_role(self):
        return self.is_admin or self.is_standard_user


def parse_groups(raw):
    """Cognito can give groups as a list or as text like '[a b]' or 'a,b'."""
    if isinstance(raw, (list, tuple, set)):
        return frozenset(str(g) for g in raw)
    if not raw:
        return frozenset()
    return frozenset(g for g in re.split(r"[\s,\[\]]+", str(raw)) if g)


def build_caller(event):
    """Return a Caller, or None when the token claims are missing."""
    request_context = event.get("requestContext") or {}
    claims = (request_context.get("authorizer") or {}).get("claims") or {}
    sub = claims.get("sub")
    if not isinstance(sub, str) or not sub:
        return None
    return Caller(
        sub=sub,
        department=str(claims.get("custom:department") or "").strip(),
        groups=parse_groups(claims.get("cognito:groups")),
    )


def can_read_task(caller, item):
    """ABAC rule.

    * The owner can always read the task.
    * An admin-auditor can read tasks of the SAME department only.
    * Everyone else: no.
    """
    if item.get("user_sub") == caller.sub:
        return True
    if caller.is_admin and caller.department:
        return item.get("department") == caller.department
    return False
