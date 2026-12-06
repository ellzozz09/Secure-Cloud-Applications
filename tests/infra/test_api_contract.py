"""Check that Terraform, the Lambda code and the OpenAPI spec agree."""
import importlib.util
import re
import zipfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[2]
API_TF = (ROOT / "terraform" / "api.tf").read_text(encoding="utf-8")


def spec_routes():
    spec = yaml.safe_load((ROOT / "src/api/openapi.yaml").read_text(encoding="utf-8"))
    return {
        (method.upper(), path)
        for path, item in spec["paths"].items()
        for method in item
        if method in {"get", "post", "put", "patch", "delete"}
    }


def test_handler_routes_match_openapi():
    text = (ROOT / "src/api/handler.py").read_text(encoding="utf-8")
    routes = set(re.findall(r'\("(GET|POST|PUT|PATCH|DELETE)", "([^"]+)"\):', text))
    assert routes == spec_routes()


def test_terraform_methods_match_openapi():
    paths = {"tasks": "/tasks", "task": "/tasks/{taskId}"}
    found = re.findall(
        r'method = "(\w+)", resource_id = aws_api_gateway_resource\.(\w+)\.id', API_TF
    )
    assert {(method, paths[name]) for method, name in found} == spec_routes()


def test_api_requires_cognito_and_waf():
    assert re.search(r'authorization\s*=\s*"COGNITO_USER_POOLS"', API_TF)
    assert not re.search(r'authorization\s*=\s*"NONE"', API_TF)
    assert "aws_wafv2_web_acl_association" in API_TF
    assert re.search(r"data_trace_enabled\s*=\s*false", API_TF)


def test_deployment_redeploys_on_method_and_integration_changes():
    block = API_TF[API_TF.index('resource "aws_api_gateway_deployment"'):]
    block = block[: block.index("lifecycle")]
    for needle in ("aws_api_gateway_method.api", "aws_api_gateway_integration.api",
                   "aws_api_gateway_authorizer.cognito", "authorization", "uri"):
        assert needle in block, needle


def test_lambda_package_is_reproducible(tmp_path):
    spec = importlib.util.spec_from_file_location("pkg", ROOT / "scripts/package_lambda.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    first = module.build(tmp_path / "a.zip")
    assert first == module.build(tmp_path / "b.zip")
    names = zipfile.ZipFile(tmp_path / "a.zip").namelist()
    assert names == ["handler.py", "validators.py"]
