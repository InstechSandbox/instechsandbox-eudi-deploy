# Deployment Repository Boundaries

## Core Rule

`instechsandbox-eudi-deploy` is the home for infrastructure as code and environment deployment.

Application repositories publish artifacts. This repository deploys them.

## What Lives Here

- ECR repository definitions and lifecycle policy configuration
- GitHub OIDC trust and AWS IAM deployment roles
- ECS cluster, task definition, and service configuration
- load balancer, DNS, TLS, and environment routing resources
- environment-specific deployment manifests and smoke orchestration

## What Does Not Live Here

- application build steps
- Docker image assembly
- repo-native test commands
- duplicated registry login and tag-construction logic that should be abstracted in `.github`

## Workflow Split

- `.github`: reusable workflow primitives for validation, packaging, and shared publication blocks
- application repositories: thin caller workflows for validation, packaging, and artifact publication
- `instechsandbox-eudi-deploy`: infrastructure planning, environment deployment, smoke checks, and rollback flows

## IaC Tooling

Phase 1 uses Terraform in this repository for AWS infrastructure as code.

That choice keeps the executable environment model in one place and avoids embedding AWS environment logic in `.github` or the application repositories.
