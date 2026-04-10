# Test Environment Deployment Manifests

This directory is reserved for environment-specific deployment manifests for the shared AWS `test` environment.

Each manifest should point to immutable published artifacts, such as container image digests, and should avoid embedding build logic.

The repository-local `plan-test-deployment` workflow may also render a generated manifest from workflow inputs when you want to inspect a candidate rollout without editing the checked-in manifest first.
