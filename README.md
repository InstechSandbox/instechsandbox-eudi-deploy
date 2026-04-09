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
