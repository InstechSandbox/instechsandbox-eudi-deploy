# AWS Account Bootstrap

This document defines the first deliberate cloud bootstrap for the blank AWS account used by the `cloud-build` workstream.

## Goal

Create the smallest durable AWS baseline needed to stop guessing:

- Terraform remote state in S3
- optional Terraform state locking in DynamoDB
- GitHub OIDC trust for Actions
- one deploy role for `instechsandbox-eudi-deploy`
- one shared publish role for the five service repositories that push into ECR

This is the point where cloud testing should start.

## Why Start Here

This layer is durable, low-cost, and directly on the path to the end state.

It avoids the wasteful part of cloud work:

- no always-on ECS services yet
- no load balancer yet
- no Route 53 or ACM yet
- no speculative runtime wiring before account and state plumbing are proven

## Operating Rule

Use this operating model for the `cloud-build` workstream:

- bootstrap the blank AWS account once from a local admin-authenticated shell
- after bootstrap, use GitHub Actions as the normal path for foundation apply, publication, and later deployment steps
- keep local development focused on application behavior, protocol debugging, and fast end-to-end iteration rather than mirroring cloud control-plane steps locally

This keeps the cloud path durable and reviewable without making day-to-day local development slower than necessary.

## Cost Profile

Expected cost at this stage is minimal:

- S3 bucket for Terraform state
- one DynamoDB PAY_PER_REQUEST table for state locking
- IAM roles and OIDC provider
- no steady compute cost

## Bootstrap Inputs

The bootstrap script uses these defaults unless you override them as environment variables:

- `AWS_REGION=eu-west-1`
- `GITHUB_OWNER=InstechSandbox` as a backward-compatible fallback when deploy and publish repositories share one owner
- `DEPLOY_GITHUB_OWNER=InstechSandbox`
- `PUBLISH_GITHUB_OWNERS=InstechSandbox,eu-digital-identity-wallet` for this workspace when local origins publish from `InstechSandbox` and upstream references remain under `eu-digital-identity-wallet`
- `STATE_BUCKET=instechsandbox-eudi-terraform-state-<account>-<region>`
- `LOCK_TABLE=instechsandbox-eudi-terraform-locks`
- `DEPLOY_ROLE_NAME=GitHubActionsInstechSandboxDeploy`
- `PUBLISH_ROLE_NAME=GitHubActionsInstechSandboxPublish`

The resulting trust model is intentionally split this way:

- the publish role trusts the five deployable service repositories on `main` and `wip/cloud-build`
- the deploy role trusts both `instechsandbox-eudi-deploy` and those same service repositories, because the shared reusable runtime-deploy workflow is called from the service repositories and therefore presents the caller repository identity to AWS OIDC
- the IAM trust policy uses one wildcard OIDC subject per allowed repository, for example `repo:InstechSandbox/eudi-srv-web-issuing-eudiw-py:*`, because enumerating individual branch refs for all caller repos can exceed the AWS `ACLSizePerRole` quota
- the deploy role policy also needs `ecr:DescribeImages`, because the runtime deploy resolves every component ref to an immutable digest before Terraform renders the runtime tfvars
- the deploy role policy also needs Route 53 record-listing and ELB attribute-read permissions, because Terraform plan refresh reads existing DNS records, listener attributes, and target-group attributes before deciding what to change
- the deploy role policy also needs IAM inline-role-policy read and write permissions such as `iam:GetRolePolicy` and `iam:PutRolePolicy`, because the runtime scaffold now manages the shared ECS execution role policy for runtime Parameter Store secrets

## Run The Bootstrap

From [instechsandbox-eudi-deploy](instechsandbox-eudi-deploy):

```sh
AWS_REGION=eu-west-1 \
DEPLOY_GITHUB_OWNER=InstechSandbox \
PUBLISH_GITHUB_OWNERS=InstechSandbox,eu-digital-identity-wallet \
./deploy/scripts/bootstrap_aws_account.sh
```

## Terminal Setup

Set up the terminal you will use for the bootstrap and verification steps before running any script.

If you are using AWS SSO, configure a named CLI profile first:

```sh
aws configure sso
```

Recommended values:

- CLI profile name: `blank-admin`
- default region: `eu-west-1`
- output format: `json`

Then log in and verify the target account:

```sh
AWS_PROFILE=blank-admin aws sso login
AWS_PROFILE=blank-admin aws sts get-caller-identity
AWS_PROFILE=blank-admin aws configure list
```

If you are using access keys instead of SSO:

```sh
aws configure --profile blank-admin
AWS_PROFILE=blank-admin aws sts get-caller-identity
AWS_PROFILE=blank-admin aws configure list
```

Before running the bootstrap, clear any stale AWS environment variables that could override the intended profile:

```sh
unset AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN AWS_PROFILE AWS_DEFAULT_PROFILE
```

Then run the bootstrap with the explicit profile:

```sh
cd /Users/bg/Dropbox/svn/code/workstreams/cloud-build/instechsandbox-eudi-deploy
AWS_PROFILE=blank-admin \
AWS_REGION=eu-west-1 \
DEPLOY_GITHUB_OWNER=InstechSandbox \
PUBLISH_GITHUB_OWNERS=InstechSandbox,eu-digital-identity-wallet \
./deploy/scripts/bootstrap_aws_account.sh
```

Use the same `AWS_PROFILE=blank-admin` pattern for any direct AWS CLI verification you do afterward.

The script will:

- create or reuse the GitHub OIDC provider
- create or reuse the Terraform state bucket
- enable bucket versioning and encryption
- create or reuse the Terraform lock table
- create or update the deploy role trust and policy
- create or update the shared publish role trust and policy

## First Real Cloud Tests

After bootstrap, use the printed ARNs and names for the first real cloud tests.

### 1. Apply The Shared Foundation

Run the GitHub Actions workflow `Deploy Test Foundation` in [instechsandbox-eudi-deploy/.github/workflows/deploy-test-foundation.yml](instechsandbox-eudi-deploy/.github/workflows/deploy-test-foundation.yml) with:

- `aws-region`: your chosen region
- `aws-role-arn`: deploy role ARN from the bootstrap output
- `backend-bucket`: state bucket from the bootstrap output
- `backend-key`: `iac/environments/test/terraform.tfstate`
- `backend-dynamodb-table`: lock table from the bootstrap output

Expected result:

- ECS cluster created
- ECR repositories created for the five service images
- CloudWatch log groups created
- Terraform state stored durably in S3

### 2. Publish One Real Image

Then run one `Publish` workflow from a single service repository with:

- `aws-region`: your chosen region
- `aws-role-arn`: publish role ARN from the bootstrap output

Expected result:

- image pushed into the matching `test/...` ECR repository
- digest reported by the publish workflow
- deployment scaffold artifact emitted

## Scope Of The Initial Roles

The deploy role is intentionally scoped to the current Terraform foundation layer:

- S3 state bucket access
- DynamoDB lock-table access
- ECR repository and lifecycle-policy management
- ECS cluster management
- CloudWatch log-group management

The publish role is intentionally scoped to pushing images into `test/*` ECR repositories.

If the Terraform scope expands to ALB, Route 53, ACM, ECS services, or SSM/Secrets Manager, expand the deploy policy at that point rather than pre-authorizing everything now.

## Local vs AWS Rule

Keep using local as the primary environment for:

- application logic
- protocol debugging
- UI behavior
- local end-to-end journey iteration

Use AWS once the work concerns:

- packaging contracts
- IAM and GitHub OIDC
- remote Terraform state
- ECR publication
- runtime assumptions that only exist in cloud
