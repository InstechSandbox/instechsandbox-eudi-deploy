#!/usr/bin/env python3

import argparse
import json
from pathlib import Path


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="Render Terraform tfvars for the test runtime scaffold from a deployment manifest."
    )
    parser.add_argument("--manifest", required=True, help="Input deployment manifest path.")
    parser.add_argument("--output", required=True, help="Output tfvars JSON path.")
    return parser.parse_args()


def main() -> None:
    args = parse_args()
    manifest_path = Path(args.manifest)
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))

    component_image_refs = {}
    desired_counts = {}

    for component in manifest.get("components", []):
      name = component["name"]
      artifact_ref = component["artifact_ref"]
      if artifact_ref.startswith("pending://"):
          raise SystemExit(f"Component {name} still has a pending artifact reference: {artifact_ref}")
      component_image_refs[name] = artifact_ref
      desired_counts[name] = 0

    output = {
        "component_image_refs": component_image_refs,
        "desired_counts": desired_counts,
    }

    output_path = Path(args.output)
    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(output, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()