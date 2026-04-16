#!/bin/sh

set -eu

AWS_PROFILE=${AWS_PROFILE:-blank-admin}
AWS_REGION=${AWS_REGION:-eu-west-1}
ECS_CLUSTER=${ECS_CLUSTER:-test-eudi}
BACKEND_SERVICE=${BACKEND_SERVICE:-test-issuer-backend}
ISSUER_FRONTEND_URL=${ISSUER_FRONTEND_URL:-https://issuer.test.instech-eudi-poc.com}
ISSUER_BACKEND_URL=${ISSUER_BACKEND_URL:-https://issuer-api.test.instech-eudi-poc.com}
FRONTEND_ID=${FRONTEND_ID:-5d725b3c-6d42-448e-8bfd-1eff1fcf152d}

require_command() {
  if ! command -v "$1" >/dev/null 2>&1; then
    printf 'Missing required command: %s\n' "$1" >&2
    exit 1
  fi
}

require_command aws
require_command curl
require_command python3

task_arn=$(
  AWS_PROFILE="$AWS_PROFILE" AWS_REGION="$AWS_REGION" \
    aws ecs list-tasks \
      --cluster "$ECS_CLUSTER" \
      --service-name "$BACKEND_SERVICE" \
      --desired-status RUNNING \
      --query 'taskArns[0]' \
      --output text
)

if [ -z "$task_arn" ] || [ "$task_arn" = "None" ]; then
  printf 'No running task found for %s in %s\n' "$BACKEND_SERVICE" "$ECS_CLUSTER" >&2
  exit 1
fi

AWS_PROFILE="$AWS_PROFILE" AWS_REGION="$AWS_REGION" \
  aws ecs describe-tasks \
    --cluster "$ECS_CLUSTER" \
    --tasks "$task_arn" \
    --query 'tasks[0].{taskDefinitionArn:taskDefinitionArn,image:containers[0].image,lastStatus:lastStatus}' \
    --output json

frontend_headers=$(mktemp)
backend_headers=$(mktemp)
trap 'rm -f "$frontend_headers" "$backend_headers"' EXIT

curl -fsS -D "$frontend_headers" -o /dev/null "$ISSUER_FRONTEND_URL/credential_offer"
curl -fsS -D "$backend_headers" -o /dev/null "$ISSUER_BACKEND_URL/credential_offer_choice?frontend_id=$FRONTEND_ID"

python3 - <<'PY' "$frontend_headers" "$backend_headers" "$ISSUER_BACKEND_URL"
from pathlib import Path
import sys

frontend_headers = Path(sys.argv[1]).read_text().splitlines()
backend_headers = Path(sys.argv[2]).read_text().splitlines()
expected_backend = sys.argv[3].rstrip('/')

def status_code(lines):
    for line in lines:
        if line.startswith('HTTP/'):
            return int(line.split()[1])
    raise SystemExit('Missing HTTP status line')

def header(lines, name):
    prefix = name.lower() + ':'
    for line in lines:
        if line.lower().startswith(prefix):
            return line.split(':', 1)[1].strip()
    return None

frontend_status = status_code(frontend_headers)
frontend_location = header(frontend_headers, 'location')
backend_status = status_code(backend_headers)

if frontend_status not in (302, 303):
    raise SystemExit(f'Expected issuer frontend redirect, got HTTP {frontend_status}')

if not frontend_location:
    raise SystemExit('Issuer frontend redirect missing Location header')

if frontend_location.startswith('https://192.168.') or 'localhost' in frontend_location:
    raise SystemExit(f'Issuer frontend redirected to local-only host: {frontend_location}')

if not frontend_location.startswith(expected_backend):
    raise SystemExit(f'Issuer frontend redirect does not target expected backend host: {frontend_location}')

if backend_status != 200:
    raise SystemExit(f'Issuer backend credential_offer_choice check failed with HTTP {backend_status}')

print('Issuer public smoke check passed')
print(f'Frontend redirect: {frontend_location}')
print(f'Backend credential_offer_choice status: {backend_status}')
PY