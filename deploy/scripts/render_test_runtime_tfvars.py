#!/usr/bin/env python3

import argparse
import json
from pathlib import Path


def ensure_string_map(component_name: str, field_name: str, value: object) -> dict[str, str]:
    if value is None:
        return {}
    if not isinstance(value, dict):
        raise SystemExit(
            f"Runtime config for component {component_name} field {field_name} must be an object of string values."
        )

    invalid_keys = [key for key, item in value.items() if not isinstance(key, str) or not isinstance(item, str)]
    if invalid_keys:
        raise SystemExit(
            f"Runtime config for component {component_name} field {field_name} must only contain string keys and values."
        )

    return value


def ensure_desired_count(component_name: str, value: object) -> int:
    if value is None:
        return 0
    if not isinstance(value, int):
        raise SystemExit(f"Runtime config for component {component_name} field desired_count must be an integer.")
    if value < 0:
        raise SystemExit(f"Runtime config for component {component_name} field desired_count must be non-negative.")
    return value


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Render Terraform tfvars for the test runtime scaffold from a deployment manifest."
    )
    parser.add_argument("--manifest", required=True, help="Input deployment manifest path.")
    parser.add_argument(
        "--runtime-config",
        help="Optional runtime configuration manifest with per-component environment variables and secret references.",
    )
    parser.add_argument(
        "--allow-zero-desired-counts",
        action="store_true",
        help="Allow a runtime config that leaves every component at desired_count=0.",
    )
    parser.add_argument("--output", required=True, help="Output tfvars JSON path.")
    return parser.parse_args()


def load_runtime_config(path: str | None) -> dict[str, dict[str, object]]:
    if not path:
        return {}

    config_path = Path(path)
    if not config_path.exists():
        raise SystemExit(f"Runtime config manifest not found: {config_path}")

    config = json.loads(config_path.read_text(encoding="utf-8"))
    component_map: dict[str, dict[str, object]] = {}

    for component in config.get("components", []):
        component_name = component["name"]
        component_map[component["name"]] = {
            "environment": ensure_string_map(component_name, "environment", component.get("environment", {})),
            "secrets": ensure_string_map(component_name, "secrets", component.get("secrets", {})),
            "desired_count": ensure_desired_count(component_name, component.get("desired_count")),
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
        component_runtime = runtime_config.get(name, {})
        desired_counts[name] = component_runtime.get("desired_count", 0)
        component_environment_variables[name] = component_runtime.get("environment", {})
        component_secret_references[name] = component_runtime.get("secrets", {})

    if not args.allow_zero_desired_counts and sum(desired_counts.values()) == 0:
        raise SystemExit(
            "Runtime config leaves every component at desired_count=0. "
            "Choose a runtime profile or pass --allow-zero-desired-counts for an intentional scale-down."
        )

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