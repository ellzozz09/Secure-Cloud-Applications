"""M5 policy tests: fail the build if the CI/CD security rules are weakened."""
import re
from pathlib import Path

import pytest
import yaml

ROOT = Path(__file__).resolve().parents[2]
ACTIVE = sorted((ROOT / ".github" / "workflows").glob("*.y*ml"))
DEFERRED = sorted((ROOT / "docs" / "security" / "deferred-workflows").glob("*"))
ALL = ACTIVE + DEFERRED


def code(path):
    """File text without full-line comments."""
    return "\n".join(
        line for line in path.read_text(encoding="utf-8").splitlines()
        if not line.lstrip().startswith("#")
    )


STATIC_KEY = re.compile(
    r"aws-access-key-id|aws-secret-access-key|aws-session-token|AKIA[0-9A-Z]{16}"
    r"|\bAWS_(?:ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)\b[\"']?\s*[:=]"
    r"|secrets\.AWS_(?:ACCESS_KEY_ID|SECRET_ACCESS_KEY|SESSION_TOKEN)\b",
    re.I,
)


def permission_errors(workflow):
    """Problems in top-level and job-level permissions of a CI workflow."""
    errors = []
    if not isinstance(workflow.get("permissions"), dict):
        errors.append("top level: declare a permissions mapping")
    scopes = {"top level": workflow.get("permissions")}
    for name, job in workflow.get("jobs", {}).items():
        if "permissions" in job:
            scopes[name] = job["permissions"]
    for name, permissions in scopes.items():
        if isinstance(permissions, dict):
            errors += [f"{name}: {k} is write" for k, v in permissions.items() if v == "write"]
        elif permissions is not None:
            errors.append(f"{name}: shorthand {permissions!r} is not allowed")
    return errors


def test_workflows_exist():
    assert ACTIVE


@pytest.mark.parametrize("path", ALL, ids=lambda p: p.name)
def test_actions_are_pinned_to_full_sha(path):
    for ref in re.findall(r"^\s*(?:-\s+)?uses:\s*([^\s#]+)", code(path), re.M):
        if not ref.startswith("./"):
            assert re.fullmatch(r"[^@]+@[0-9a-f]{40}", ref), ref


@pytest.mark.parametrize("path", ALL, ids=lambda p: p.name)
def test_no_terraform_apply_or_destroy(path):
    assert not re.search(r"terraform\s+(apply|destroy)", code(path))


@pytest.mark.parametrize("path", ALL, ids=lambda p: p.name)
def test_no_static_aws_keys(path):
    assert not STATIC_KEY.search(code(path))


@pytest.mark.parametrize("line", [
    "AWS_ACCESS_KEY_ID: ${{ secrets.KEY }}",
    "AWS_SECRET_ACCESS_KEY=abc",
    'echo "AWS_SESSION_TOKEN=$T" >> "$GITHUB_ENV"',
    "export AWS_ACCESS_KEY_ID=abc",
    "key: ${{ secrets.AWS_SECRET_ACCESS_KEY }}",
    "aws-access-key-id: x",
])
def test_static_key_detector_catches(line):
    assert STATIC_KEY.search(line)


@pytest.mark.parametrize("line", [
    "unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN",
    "role-to-assume: ${{ vars.AWS_DEPLOY_ROLE_ARN }}",
])
def test_static_key_detector_allows(line):
    assert not STATIC_KEY.search(line)


@pytest.mark.parametrize("path", ACTIVE, ids=lambda p: p.name)
def test_least_privilege_defaults(path):
    workflow = yaml.safe_load(path.read_text(encoding="utf-8"))
    assert permission_errors(workflow) == []
    assert "pull_request_target" not in code(path)


@pytest.mark.parametrize("job_permissions", [{"contents": "write"}, "write-all"])
def test_job_level_write_is_rejected(job_permissions):
    workflow = {
        "permissions": {"contents": "read"},
        "jobs": {"build": {"permissions": job_permissions}},
    }
    assert permission_errors(workflow)


@pytest.mark.parametrize("path", ALL, ids=lambda p: p.name)
def test_failures_are_not_ignored(path):
    text = code(path)
    assert not re.search(r"continue-on-error:\s*true", text)
    for line in text.splitlines():
        if "|| true" in line:
            # grep exits 1 when it finds nothing; that is the only allowed case.
            assert "grep -v '^terraform/'" in line, line
