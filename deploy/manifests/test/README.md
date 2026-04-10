# Test Environment Deployment Manifests

This directory is reserved for environment-specific deployment manifests for the shared AWS `test` environment.

Each manifest should point to immutable published artifacts, such as container image digests, and should avoid embedding build logic.

The repository-local `plan-test-deployment` workflow may also render a generated manifest from workflow inputs when you want to inspect a candidate rollout without editing the checked-in manifest first.

This directory also contains `test-runtime-config.json`, which defines the reviewed ECS runtime configuration contract for the `test` environment:

- `environment`: plain environment variables that are safe to keep in reviewed config
- `secrets`: secret references such as SSM parameter names or ARNs that should be injected at runtime rather than committed as values
