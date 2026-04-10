#!/usr/bin/env python3

import argparse
import json
from pathlib import Path


DEFAULT_COMPONENTS = [
    {
        "name": "issuer-auth-server",
        "artifact_kind": "container-image",
        "artifact_ref": "pending://test/eudi-srv-issuer-oidc-py",
    },
    {
        "name": "issuer-backend",
        "artifact_kind": "container-image",
        "artifact_ref": "pending://test/eudi-srv-web-issuing-eudiw-py",
    },
    {
        "name": "issuer-frontend",
        "artifact_kind": "container-image",
        "artifact_ref": "pending://test/eudi-srv-web-issuing-frontend-eudiw-py",
    },
    {
        "name": "verifier-backend",
        "artifact_kind": "container-image",
        "artifact_ref": "pending://test/av-srv-web-verifier-endpoint-23220-4-kt",
    },
    {
        "name": "verifier-ui",
        "artifact_kind": "container-image",
        "artifact_ref": "pending://test/eudi-web-verifier",
    },
]


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Render a test-environment deployment manifest from immutable artifact references."
    )
    parser.add_argument("--output", required=True, help="Output JSON manifest path.")
    parser.add_argument(
        "--base-manifest",
        help="Optional existing manifest to use as the base before applying overrides.",
    )
    parser.add_argument("--issuer-auth-server-ref")
    parser.add_argument("--issuer-backend-ref")
    parser.add_argument("--issuer-frontend-ref")
    parser.add_argument("--verifier-backend-ref")
    parser.add_argument("--verifier-ui-ref")
    return parser.parse_args()


def load_manifest(path: str | None) -> dict:
    if not path:
        return {"environment": "test", "components": list(DEFAULT_COMPONENTS)}

    manifest_path = Path(path)
    return json.loads(manifest_path.read_text(encoding="utf-8"))


def apply_overrides(manifest: dict, args: argparse.Namespace) -> dict:
    overrides = {
        "issuer-auth-server": args.issuer_auth_server_ref,
        "issuer-backend": args.issuer_backend_ref,
        "issuer-frontend": args.issuer_frontend_ref,
        "verifier-backend": args.verifier_backend_ref,
        "verifier-ui": args.verifier_ui_ref,
    }

    component_map = {component["name"]: component for component in manifest.get("components", [])}
    for component in DEFAULT_COMPONENTS:
        component_map.setdefault(component["name"], dict(component))

    for component_name, artifact_ref in overrides.items():
        if artifact_ref:
            component_map[component_name]["artifact_ref"] = artifact_ref

    manifest["environment"] = "test"
    manifest["components"] = [component_map[component["name"]] for component in DEFAULT_COMPONENTS]
    return manifest


def main() -> None:
    args = parse_args()
    manifest = load_manifest(args.base_manifest)
    rendered = apply_overrides(manifest, args)

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(rendered, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()