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
    assert not re.search(
        r"aws-access-key-id|aws-secret-access-key|AKIA[0-9A-Z]{16}", code(path)
    )


@pytest.mark.parametrize("path", ACTIVE, ids=lambda p: p.name)
def test_least_privilege_defaults(path):
    workflow = yaml.safe_load(path.read_text(encoding="utf-8"))
    permissions = workflow.get("permissions")
    assert isinstance(permissions, dict), "declare top-level permissions"
    assert "write" not in permissions.values()
    assert "pull_request_target" not in code(path)


@pytest.mark.parametrize("path", ALL, ids=lambda p: p.name)
def test_failures_are_not_ignored(path):
    text = code(path)
    assert not re.search(r"continue-on-error:\s*true", text)
    for line in text.splitlines():
        if "|| true" in line:
            # grep exits 1 when it finds nothing; that is the only allowed case.
            assert "grep -v '^terraform/'" in line, line
