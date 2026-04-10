#!/usr/bin/env python3

import argparse
import json
from pathlib import Path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Render Terraform tfvars for the test runtime scaffold from a deployment manifest."
    )
    parser.add_argument("--manifest", required=True, help="Input deployment manifest path.")
    parser.add_argument(
        "--runtime-config",
        help="Optional runtime configuration manifest with per-component environment variables and secret references.",
    )
    parser.add_argument("--output", required=True, help="Output tfvars JSON path.")
    return parser.parse_args()


def load_runtime_config(path: str | None) -> dict[str, dict[str, dict[str, str]]]:
    if not path:
        return {}

    config_path = Path(path)
    if not config_path.exists():
        raise SystemExit(f"Runtime config manifest not found: {config_path}")

    config = json.loads(config_path.read_text(encoding="utf-8"))
    component_map: dict[str, dict[str, dict[str, str]]] = {}

    for component in config.get("components", []):
        component_map[component["name"]] = {
            "environment": component.get("environment", {}),
            "secrets": component.get("secrets", {}),
        }

    return component_map


def main() -> None:
    args = parse_args()
    manifest_path = Path(args.manifest)
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    runtime_config = load_runtime_config(args.runtime_config)

    component_image_refs = {}
    component_environment_variables = {}
    component_secret_references = {}
    desired_counts = {}

    for component in manifest.get("components", []):
        name = component["name"]
        artifact_ref = component["artifact_ref"]
        if artifact_ref.startswith("pending://"):
            raise SystemExit(f"Component {name} still has a pending artifact reference: {artifact_ref}")
        component_image_refs[name] = artifact_ref
        desired_counts[name] = 0

        component_runtime = runtime_config.get(name, {})
        component_environment_variables[name] = component_runtime.get("environment", {})
        component_secret_references[name] = component_runtime.get("secrets", {})

    output = {
        "component_image_refs": component_image_refs,
        "component_environment_variables": component_environment_variables,
        "component_secret_references": component_secret_references,
        "desired_counts": desired_counts,
    }

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(output, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()