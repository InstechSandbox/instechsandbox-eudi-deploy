# Deployment Workflows

This directory is reserved for repository-local workflows that plan infrastructure, deploy published artifacts, run smoke checks, and support rollback.

It should not duplicate generic workflow logic that belongs in the shared `.github` repository.

Current repository-local workflows include:

- `infrastructure-check.yml`: deterministic Terraform formatting and validation gates
- `plan-test-deployment.yml`: test-environment manifest rendering and deployment-plan summary
- `deploy-test-foundation.yml`: manual apply path for the current Terraform-based `test` foundation, with local bootstrap state by default and optional S3 backend inputs
- `deploy-test-runtime.yml`: manual apply path for the separate `test-runtime` Terraform root that consumes immutable image references and creates ECS runtime scaffolding with zero desired count by default

Bootstrap prerequisites for the blank AWS account are documented in [docs/AWS_Account_Bootstrap.md](docs/AWS_Account_Bootstrap.md).
