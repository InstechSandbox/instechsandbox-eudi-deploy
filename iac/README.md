# IaC Layout

This directory contains the Terraform-based infrastructure as code for the deployment repository.

## Intended Structure

- `modules/`: reusable Terraform modules
- `environments/test/`: the phase-1 shared AWS `test` environment root module

Phase 1 uses Terraform so the AWS environment model is executable and reviewable from the start.
