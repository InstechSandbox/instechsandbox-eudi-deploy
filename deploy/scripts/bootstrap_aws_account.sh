#!/usr/bin/env bash

set -euo pipefail

if ! command -v aws >/dev/null 2>&1; then
  echo "aws CLI is required" >&2
  exit 1
fi

ACCOUNT_ID="${AWS_ACCOUNT_ID:-$(aws sts get-caller-identity --query Account --output text)}"
AWS_REGION="${AWS_REGION:-eu-west-1}"
GITHUB_OWNER="${GITHUB_OWNER:-InstechSandbox}"
DEPLOY_GITHUB_OWNER="${DEPLOY_GITHUB_OWNER:-$GITHUB_OWNER}"
PUBLISH_GITHUB_OWNER="${PUBLISH_GITHUB_OWNER:-$GITHUB_OWNER}"
PUBLISH_GITHUB_OWNERS="${PUBLISH_GITHUB_OWNERS:-$PUBLISH_GITHUB_OWNER}"
STATE_BUCKET="${STATE_BUCKET:-instechsandbox-eudi-terraform-state-${ACCOUNT_ID}-${AWS_REGION}}"
LOCK_TABLE="${LOCK_TABLE:-instechsandbox-eudi-terraform-locks}"
DEPLOY_ROLE_NAME="${DEPLOY_ROLE_NAME:-GitHubActionsInstechSandboxDeploy}"
PUBLISH_ROLE_NAME="${PUBLISH_ROLE_NAME:-GitHubActionsInstechSandboxPublish}"
OIDC_PROVIDER_URL="${OIDC_PROVIDER_URL:-https://token.actions.githubusercontent.com}"
OIDC_THUMBPRINT="${OIDC_THUMBPRINT:-6938fd4d98bab03faadb97b34396831e3780aea1}"

DEPLOY_REPO_SUBJECTS=(
  "repo:${DEPLOY_GITHUB_OWNER}/instechsandbox-eudi-deploy:*"
)

DEPLOY_ROLE_SUBJECTS=(
  "${DEPLOY_REPO_SUBJECTS[@]}"
)

PUBLISH_REPO_SUBJECTS=(
)

IFS=',' read -r -a publish_github_owners <<< "$PUBLISH_GITHUB_OWNERS"
for publish_owner in "${publish_github_owners[@]}"; do
  publish_owner="${publish_owner//[[:space:]]/}"
  [[ -z "$publish_owner" ]] && continue
  repo_subjects=(
    "repo:${publish_owner}/eudi-srv-issuer-oidc-py:*"
    "repo:${publish_owner}/eudi-srv-web-issuing-eudiw-py:*"
    "repo:${publish_owner}/eudi-srv-web-issuing-frontend-eudiw-py:*"
    "repo:${publish_owner}/av-srv-web-verifier-endpoint-23220-4-kt:*"
    "repo:${publish_owner}/eudi-web-verifier:*"
  )
  PUBLISH_REPO_SUBJECTS+=("${repo_subjects[@]}")
  DEPLOY_ROLE_SUBJECTS+=("${repo_subjects[@]}")
done

tmp_dir="$(mktemp -d)"
trap 'rm -rf "$tmp_dir"' EXIT

join_subjects_json() {
  local first=1
  printf '['
  for subject in "$@"; do
    if [[ $first -eq 0 ]]; then
      printf ','
    fi
    first=0
    printf '"%s"' "$subject"
  done
  printf ']'
}

ensure_oidc_provider() {
  local provider_arn
  provider_arn="arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"

  if aws iam get-open-id-connect-provider --open-id-connect-provider-arn "$provider_arn" >/dev/null 2>&1; then
    echo "OIDC provider already exists: $provider_arn"
    return
  fi

  aws iam create-open-id-connect-provider \
    --url "$OIDC_PROVIDER_URL" \
    --client-id-list sts.amazonaws.com \
    --thumbprint-list "$OIDC_THUMBPRINT" >/dev/null

  echo "Created OIDC provider: $provider_arn"
}

ensure_state_bucket() {
  if aws s3api head-bucket --bucket "$STATE_BUCKET" >/dev/null 2>&1; then
    echo "State bucket already exists: $STATE_BUCKET"
  else
    if [[ "$AWS_REGION" == "us-east-1" ]]; then
      aws s3api create-bucket --bucket "$STATE_BUCKET" >/dev/null
    else
      aws s3api create-bucket \
        --bucket "$STATE_BUCKET" \
        --create-bucket-configuration LocationConstraint="$AWS_REGION" >/dev/null
    fi
    echo "Created state bucket: $STATE_BUCKET"
  fi

  aws s3api put-bucket-versioning \
    --bucket "$STATE_BUCKET" \
    --versioning-configuration Status=Enabled >/dev/null

  aws s3api put-bucket-encryption \
    --bucket "$STATE_BUCKET" \
    --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}' >/dev/null

  aws s3api put-public-access-block \
    --bucket "$STATE_BUCKET" \
    --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true >/dev/null

  echo "Configured bucket versioning, encryption, and public access block"
}

ensure_lock_table() {
  if aws dynamodb describe-table --table-name "$LOCK_TABLE" >/dev/null 2>&1; then
    echo "Lock table already exists: $LOCK_TABLE"
    return
  fi

  aws dynamodb create-table \
    --table-name "$LOCK_TABLE" \
    --attribute-definitions AttributeName=LockID,AttributeType=S \
    --key-schema AttributeName=LockID,KeyType=HASH \
    --billing-mode PAY_PER_REQUEST >/dev/null

  echo "Created lock table: $LOCK_TABLE"
}

write_trust_policy() {
  local role_name="$1"
  shift
  local subjects_json
  subjects_json="$(join_subjects_json "$@")"
  cat > "$tmp_dir/${role_name}-trust.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Federated": "arn:aws:iam::${ACCOUNT_ID}:oidc-provider/token.actions.githubusercontent.com"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "token.actions.githubusercontent.com:sub": ${subjects_json}
        }
      }
    }
  ]
}
EOF
}

write_deploy_policy() {
  cat > "$tmp_dir/${DEPLOY_ROLE_NAME}-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "s3:ListBucket",
        "s3:GetBucketVersioning",
        "s3:GetEncryptionConfiguration",
        "s3:GetBucketLocation"
      ],
      "Resource": "arn:aws:s3:::${STATE_BUCKET}"
    },
    {
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:PutObject",
        "s3:DeleteObject"
      ],
      "Resource": "arn:aws:s3:::${STATE_BUCKET}/*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "dynamodb:DescribeTable",
        "dynamodb:GetItem",
        "dynamodb:PutItem",
        "dynamodb:DeleteItem"
      ],
      "Resource": "arn:aws:dynamodb:${AWS_REGION}:${ACCOUNT_ID}:table/${LOCK_TABLE}"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ec2:AuthorizeSecurityGroupEgress",
        "ec2:AuthorizeSecurityGroupIngress",
        "ec2:CreateInternetGateway",
        "ec2:CreateRoute",
        "ec2:CreateRouteTable",
        "ec2:CreateSecurityGroup",
        "ec2:CreateSubnet",
        "ec2:CreateTags",
        "ec2:CreateVpc",
        "ec2:DeleteInternetGateway",
        "ec2:DeleteRoute",
        "ec2:DeleteRouteTable",
        "ec2:DeleteSecurityGroup",
        "ec2:DeleteSubnet",
        "ec2:DeleteTags",
        "ec2:DeleteVpc",
        "ec2:DescribeAvailabilityZones",
        "ec2:DescribeInternetGateways",
        "ec2:DescribeRouteTables",
        "ec2:DescribeSecurityGroupRules",
        "ec2:DescribeSecurityGroups",
        "ec2:DescribeSubnets",
        "ec2:DescribeVpcAttribute",
        "ec2:DescribeVpcs",
        "ec2:ModifyVpcAttribute",
        "ec2:DetachInternetGateway",
        "ec2:AttachInternetGateway",
        "ec2:AssociateRouteTable",
        "ec2:DisassociateRouteTable",
        "ec2:ModifySubnetAttribute",
        "ec2:RevokeSecurityGroupEgress",
        "ec2:RevokeSecurityGroupIngress",
        "acm:AddTagsToCertificate",
        "acm:DeleteCertificate",
        "acm:DescribeCertificate",
        "acm:ListTagsForCertificate",
        "acm:RemoveTagsFromCertificate",
        "acm:RequestCertificate",
        "elasticloadbalancing:AddTags",
        "elasticloadbalancing:CreateListener",
        "elasticloadbalancing:CreateLoadBalancer",
        "elasticloadbalancing:CreateRule",
        "elasticloadbalancing:CreateTargetGroup",
        "elasticloadbalancing:DeleteListener",
        "elasticloadbalancing:DeleteLoadBalancer",
        "elasticloadbalancing:DeleteRule",
        "elasticloadbalancing:DeleteTargetGroup",
        "elasticloadbalancing:DeregisterTargets",
        "elasticloadbalancing:DescribeListeners",
        "elasticloadbalancing:DescribeListenerAttributes",
        "elasticloadbalancing:DescribeLoadBalancerAttributes",
        "elasticloadbalancing:DescribeLoadBalancers",
        "elasticloadbalancing:DescribeRules",
        "elasticloadbalancing:DescribeTags",
        "elasticloadbalancing:DescribeTargetGroups",
        "elasticloadbalancing:DescribeTargetGroupAttributes",
        "elasticloadbalancing:DescribeTargetHealth",
        "elasticloadbalancing:ModifyListener",
        "elasticloadbalancing:ModifyLoadBalancerAttributes",
        "elasticloadbalancing:ModifyRule",
        "elasticloadbalancing:ModifyTargetGroup",
        "elasticloadbalancing:ModifyTargetGroupAttributes",
        "elasticloadbalancing:RegisterTargets",
        "elasticloadbalancing:RemoveTags",
        "route53:ChangeResourceRecordSets",
        "route53:CreateHostedZone",
        "route53:DeleteHostedZone",
        "route53:GetChange",
        "route53:GetHostedZone",
        "route53:ListHostedZonesByName",
        "route53:ListResourceRecordSets",
        "ecr:CreateRepository",
        "ecr:DeleteRepository",
        "ecr:DescribeImages",
        "ecr:DescribeRepositories",
        "ecr:GetLifecyclePolicy",
        "ecr:ListTagsForResource",
        "ecr:PutLifecyclePolicy",
        "ecr:DeleteLifecyclePolicy",
        "ecr:SetRepositoryPolicy",
        "ecr:DeleteRepositoryPolicy",
        "ecr:TagResource",
        "ecr:UntagResource",
        "ecs:CreateService",
        "ecs:CreateCluster",
        "ecs:DeleteCluster",
        "ecs:DeleteService",
        "ecs:DescribeClusters",
        "ecs:DescribeServices",
        "ecs:DescribeTaskDefinition",
        "ecs:DeregisterTaskDefinition",
        "ecs:ListTagsForResource",
        "ecs:RegisterTaskDefinition",
        "ecs:TagResource",
        "ecs:UntagResource",
        "ecs:UpdateService",
        "servicediscovery:CreatePrivateDnsNamespace",
        "servicediscovery:CreateService",
        "servicediscovery:DeleteNamespace",
        "servicediscovery:DeleteService",
        "servicediscovery:DeregisterInstance",
        "servicediscovery:GetNamespace",
        "servicediscovery:GetOperation",
        "servicediscovery:GetService",
        "servicediscovery:ListInstances",
        "servicediscovery:ListNamespaces",
        "servicediscovery:ListServices",
        "servicediscovery:ListTagsForResource",
        "servicediscovery:RegisterInstance",
        "servicediscovery:TagResource",
        "servicediscovery:UntagResource",
        "servicediscovery:UpdateService",
        "iam:AttachRolePolicy",
        "iam:CreateRole",
        "iam:CreateServiceLinkedRole",
        "iam:DeleteRole",
        "iam:DeleteRolePolicy",
        "iam:DeleteServiceLinkedRole",
        "iam:DetachRolePolicy",
        "iam:GetRole",
        "iam:GetRolePolicy",
        "iam:GetServiceLinkedRoleDeletionStatus",
        "iam:ListAttachedRolePolicies",
        "iam:ListRolePolicies",
        "iam:PassRole",
        "iam:PutRolePolicy",
        "iam:TagRole",
        "iam:UntagRole",
        "iam:UpdateAssumeRolePolicy",
        "logs:CreateLogGroup",
        "logs:DeleteLogGroup",
        "logs:DescribeLogGroups",
        "logs:ListTagsForResource",
        "logs:PutRetentionPolicy",
        "logs:DeleteRetentionPolicy",
        "logs:TagResource",
        "logs:UntagResource"
      ],
      "Resource": "*"
    }
  ]
}
EOF
}

write_publish_policy() {
  cat > "$tmp_dir/${PUBLISH_ROLE_NAME}-policy.json" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": [
        "ecr:GetAuthorizationToken"
      ],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": [
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:CompleteLayerUpload",
        "ecr:DescribeImages",
        "ecr:DescribeRepositories",
        "ecr:GetDownloadUrlForLayer",
        "ecr:InitiateLayerUpload",
        "ecr:ListImages",
        "ecr:PutImage",
        "ecr:UploadLayerPart"
      ],
      "Resource": "arn:aws:ecr:${AWS_REGION}:${ACCOUNT_ID}:repository/test/*"
    }
  ]
}
EOF
}

ensure_role_with_policy() {
  local role_name="$1"
  local trust_file="$2"
  local policy_file="$3"

  if aws iam get-role --role-name "$role_name" >/dev/null 2>&1; then
    aws iam update-assume-role-policy --role-name "$role_name" --policy-document "file://${trust_file}" >/dev/null
    echo "Updated trust policy for role: $role_name"
  else
    aws iam create-role \
      --role-name "$role_name" \
      --assume-role-policy-document "file://${trust_file}" >/dev/null
    echo "Created role: $role_name"
  fi

  aws iam put-role-policy \
    --role-name "$role_name" \
    --policy-name "${role_name}InlinePolicy" \
    --policy-document "file://${policy_file}" >/dev/null

  echo "Applied inline policy for role: $role_name"
}

ensure_oidc_provider
ensure_state_bucket
ensure_lock_table

write_trust_policy "$DEPLOY_ROLE_NAME" "${DEPLOY_ROLE_SUBJECTS[@]}"
write_trust_policy "$PUBLISH_ROLE_NAME" "${PUBLISH_REPO_SUBJECTS[@]}"
write_deploy_policy
write_publish_policy

ensure_role_with_policy "$DEPLOY_ROLE_NAME" "$tmp_dir/${DEPLOY_ROLE_NAME}-trust.json" "$tmp_dir/${DEPLOY_ROLE_NAME}-policy.json"
ensure_role_with_policy "$PUBLISH_ROLE_NAME" "$tmp_dir/${PUBLISH_ROLE_NAME}-trust.json" "$tmp_dir/${PUBLISH_ROLE_NAME}-policy.json"

cat <<EOF

Bootstrap complete.

AWS account: ${ACCOUNT_ID}
Region: ${AWS_REGION}
Deploy GitHub owner: ${DEPLOY_GITHUB_OWNER}
Publish GitHub owners: ${PUBLISH_GITHUB_OWNERS}
Terraform state bucket: ${STATE_BUCKET}
Terraform lock table: ${LOCK_TABLE}
Deploy role ARN: arn:aws:iam::${ACCOUNT_ID}:role/${DEPLOY_ROLE_NAME}
Publish role ARN: arn:aws:iam::${ACCOUNT_ID}:role/${PUBLISH_ROLE_NAME}

Next steps:
1. Run the deploy repository workflow 'Deploy Test Foundation' with:
   - aws-region=${AWS_REGION}
   - aws-role-arn=arn:aws:iam::${ACCOUNT_ID}:role/${DEPLOY_ROLE_NAME}
   - backend-bucket=${STATE_BUCKET}
   - backend-key=iac/environments/test/terraform.tfstate
   - backend-dynamodb-table=${LOCK_TABLE}
2. Run one service publish workflow with:
   - aws-region=${AWS_REGION}
   - aws-role-arn=arn:aws:iam::${ACCOUNT_ID}:role/${PUBLISH_ROLE_NAME}
EOF