# Test Foundation Module

This Terraform module defines the first shared AWS platform resources for the phase-1 `test` environment.

Current scope:

- a shared ECS cluster for the issuer and verifier workloads
- ECR repositories for the initial service images
- CloudWatch log groups for those services

It is intentionally narrow. Load balancers, IAM trust, DNS, certificates, secrets, and per-service task definitions should be added incrementally in later changesets.