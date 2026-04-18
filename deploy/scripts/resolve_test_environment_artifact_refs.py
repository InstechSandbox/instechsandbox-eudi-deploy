#!/usr/bin/env python3

import argparse
import json
import subprocess
from pathlib import Path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Resolve deployment manifest image references to immutable ECR digests."
    )
    parser.add_argument("--manifest", required=True, help="Input deployment manifest path.")
    parser.add_argument("--aws-region", required=True, help="AWS region hosting the target ECR repositories.")
    parser.add_argument("--output", required=True, help="Output JSON manifest path.")
    return parser.parse_args()


def run_aws_command(*args: str) -> str:
    result = subprocess.run(
        ["aws", *args],
        check=True,
        capture_output=True,
        text=True,
    )
    return result.stdout.strip()


def resolve_registry(region: str) -> str:
    account_id = run_aws_command("sts", "get-caller-identity", "--query", "Account", "--output", "text")
    return f"{account_id}.dkr.ecr.{region}.amazonaws.com"


def resolve_digest(repository_name: str, tag: str, region: str) -> str:
    digest = run_aws_command(
        "ecr",
        "describe-images",
        "--region",
        region,
        "--repository-name",
        repository_name,
        "--image-ids",
        f"imageTag={tag}",
        "--query",
        "imageDetails[0].imageDigest",
        "--output",
        "text",
    )
    if not digest or digest == "None":
        raise SystemExit(f"No ECR digest found for {repository_name}:{tag}")
    return digest


def split_repository_and_tag(artifact_ref: str) -> tuple[str, str] | None:
    if "@" in artifact_ref:
        return None

    last_slash = artifact_ref.rfind("/")
    last_colon = artifact_ref.rfind(":")
    if last_colon <= last_slash:
        return None

    return artifact_ref[:last_colon], artifact_ref[last_colon + 1 :]


def resolve_artifact_ref(artifact_ref: str, registry: str, region: str) -> str:
    if artifact_ref.startswith("pending://"):
        repository_name = artifact_ref.removeprefix("pending://")
        digest = resolve_digest(repository_name, "main", region)
        return f"{registry}/{repository_name}@{digest}"

    split_ref = split_repository_and_tag(artifact_ref)
    if not split_ref:
        return artifact_ref

    repository_ref, tag = split_ref
    registry_prefix = f"{registry}/"
    if not repository_ref.startswith(registry_prefix):
        return artifact_ref

    repository_name = repository_ref.removeprefix(registry_prefix)
    digest = resolve_digest(repository_name, tag, region)
    return f"{registry}/{repository_name}@{digest}"


def main() -> None:
    args = parse_args()
    manifest = json.loads(Path(args.manifest).read_text(encoding="utf-8"))
    registry = resolve_registry(args.aws_region)

    for component in manifest.get("components", []):
        component["artifact_ref"] = resolve_artifact_ref(component["artifact_ref"], registry, args.aws_region)

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()