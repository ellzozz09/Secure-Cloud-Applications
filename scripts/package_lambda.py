"""Build build/lambda.zip from src/api (reproducible) and print its SHA-256.

boto3 is not bundled: the AWS Lambda Python runtime already provides it.
"""
import hashlib
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def build(output=ROOT / "build" / "lambda.zip"):
    sources = sorted((ROOT / "src" / "api").glob("*.py"))
    if not sources:
        raise SystemExit("No Lambda sources found in src/api")
    output.parent.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(output, "w") as archive:
        for source in sources:
            info = zipfile.ZipInfo(source.name, date_time=(1980, 1, 1, 0, 0, 0))
            info.external_attr = 0o644 << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            archive.writestr(info, source.read_bytes())
    return hashlib.sha256(output.read_bytes()).hexdigest()


if __name__ == "__main__":
    print(build())
