# instechsandbox-eudi-deploy

This repository is the dedicated home for cloud environment deployment and infrastructure as code for the InstechSandbox EUDI proof of concept.

## Purpose

This repository owns the AWS `test` environment definition and the workflows that deploy already-built immutable artifacts into that environment.

It should consume published artifact references from the application repositories rather than rebuilding application artifacts locally.

For phase 1, Terraform is the chosen infrastructure as code toolchain for this repository.

## Repository Boundaries

This repository owns:

- infrastructure as code for shared AWS resources and application runtime wiring
- environment-specific deployment manifests
- deployment orchestration, smoke entry points, and rollback mechanics

This repository does not own:

- application source code
- repo-native validation logic
- Dockerfiles or mobile build definitions
- copy-pasted artifact publication logic from application repositories

## Expected Inputs

Application repositories should publish immutable artifacts first.

Examples:

- container image tags or digests for issuer and verifier services
- mobile release bundle references for later Android or iOS publication flows

Deployment workflows in this repository should then consume those published references for rollout into the `test` environment.

## Initial Layout

- `.github/workflows`: deploy and infrastructure workflows for this repository
- `docs`: repository-specific deployment notes
- `iac/modules`: reusable infrastructure modules
- `iac/environments/test`: phase-1 AWS `test` environment composition
- `deploy/manifests/test`: deployable component manifests keyed by environment
- `deploy/scripts`: thin deploy and smoke helper scripts when a workflow needs them

## Current Baseline

The initial baseline in this repository now includes:

- a Terraform root for the shared AWS `test` environment
- a Terraform module that defines the first shared platform resources for phase 1
- repository-local workflow scaffolding for Terraform validation and deployment planning

## Deployment Planning Inputs

The `plan-test-deployment` workflow can now plan against either:

- the checked-in manifest at `deploy/manifests/test/test-environment.json`
- workflow-dispatch inputs that provide immutable image references for the five phase-1 service components

When image references are provided through workflow inputs, the workflow renders a generated manifest artifact first and then summarizes the resulting deployment plan from that rendered file.

## Test Foundation Deployment

The repository now also includes a `deploy-test-foundation` workflow that applies the current Terraform-based `test` foundation through GitHub OIDC.

At the current baseline, that workflow is explicitly a bootstrap path:

- it applies the Terraform root in `iac/environments/test`
- it defaults to `terraform init -backend=false` when no backend bucket is provided
- it can switch to an S3 backend when you provide `backend-bucket` and optional `backend-dynamodb-table` workflow inputs
- it uploads Terraform outputs only; bootstrap-local state remains local to the workflow runner and is not published as an artifact
- it takes the AWS role ARN as a required workflow-dispatch input

That is sufficient for the first shared-environment foundation deployment, while still allowing a controlled transition to remote state once the backend resources exist.

## Test Runtime Scaffold

The repository now also includes a separate Terraform runtime root in `iac/environments/test-runtime` plus a `deploy-test-runtime` workflow.

This runtime scaffold intentionally consumes immutable image references from the deployment manifest and creates only the lowest-cost runtime prerequisites needed for the next deployment step:

- a dedicated VPC for the shared `test` runtime layer
- two public subnets and Internet routing
- a shared ECS service security group
- the ECS service-linked role when the AWS account does not have it yet
- ECS task execution and task roles
- ECS task definitions and ECS services for the five phase-1 components

When you are ready to expose the runtime publicly, the same runtime root can also create one shared public ALB plus Route 53 aliases and ACM certificate wiring for the five component hostnames. That keeps the always-on ingress footprint to a single load balancer instead of one public entry point per service.

That shared ALB path is also the durable-name strategy for this stream. Public users and mobile wallets should resolve stable Route 53 hostnames that alias to the ALB, not per-task public IPs. Do not treat ECS task public addresses as durable endpoints, and do not plan around attaching Elastic IPs to individual services as the default public naming model.

By default, the workflow renders Terraform variables from the deployment manifest and applies the ECS services with `desired_count = 0` for every component.

That means the runtime scaffold is real and reviewable, but does not start always-on application tasks until the runtime configuration and secret contract for each service is intentionally wired.

The runtime workflow also supports a checked-in runtime configuration manifest. That contract carries per-service plain environment variables and secret references so configuration can be reviewed explicitly instead of being implied by image rebuilds.

The checked-in runtime configuration manifest may also carry review metadata such as required environment keys, required secrets, service dependencies, and current blockers. The renderer only injects the `environment` and `secrets` maps into ECS task definitions, so unresolved cloud inputs should stay out of those two maps until DNS, ingress, and secret storage are actually provisioned.

The runtime config contract can also carry a per-component `desired_count`. The tfvars renderer defaults every service to `0`, but a generated or reviewed runtime-config manifest can intentionally raise selected components above zero when you are ready to activate a specific public slice.

The public ingress path is intentionally input-driven. Enable it only when you have a delegated Route 53 hosted zone and either:

- provide `public-base-domain` plus `public-hosted-zone-id` so Terraform can request and DNS-validate an ACM certificate for the component hostnames, or
- provide `public-certificate-arn` if certificate issuance is already handled elsewhere.

To reduce manual assembly, the runtime workflow can also generate a runtime-config manifest directly from the chosen `public-base-domain` plus one of three profiles:

- `verifier-first`: starts the verifier backend and verifier UI with public URLs derived from the base domain
- `issuer-first`: starts the issuer auth server, backend, and frontend with public URLs derived from the base domain
- `full-public-demo`: starts the full five-component slice with public URLs derived from the base domain

For cloud-facing TLS, the intended direction is not to copy the local self-signed certificate model into AWS. The cloud path should use Route 53 plus ACM-managed certificates on public entry points, with service configuration and secret material injected explicitly at runtime.

## Recommended First Cloud Step

The recommended first cloud step for a blank AWS account is now documented in [docs/AWS_Account_Bootstrap.md](docs/AWS_Account_Bootstrap.md).

Use [deploy/scripts/bootstrap_aws_account.sh](deploy/scripts/bootstrap_aws_account.sh) once from an AWS-admin shell to create:

- the Terraform state bucket
- the Terraform lock table
- the GitHub OIDC provider
- the deploy role for this repository
- the shared publish role for the five service repositories

Operationally, the intended model is:

- bootstrap the blank AWS account once from a local admin shell
- then use GitHub Actions as the standard path for foundation apply, image publication, and later deployment steps
- keep local development focused on fast application and protocol iteration rather than reproducing cloud orchestration locally

