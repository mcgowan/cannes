#!/usr/bin/env bash
#
# Provision / deploy the AWS datastore for the cannes note app.
#
# This is the app's "DB deployment": it creates (or reconciles) the S3 bucket,
# the least-privilege IAM user + policy the app authenticates with, and seeds
# the per-page note files.
#
# It is IDEMPOTENT — safe to run repeatedly. It never overwrites existing note
# content (files are only created when absent), so re-running is a no-op once
# everything is in place.
#
# Run it with admin AWS credentials (not the app's scoped key):
#
#   ./scripts/provision_aws.sh
#
# Override any of these via environment variables:
#   CANNES_BUCKET   (default: cannes-store)
#   CANNES_REGION   (default: us-east-1)
#   CANNES_PREFIX   (default: empty;  e.g. "cannes/")
#   CANNES_IAM_USER (default: cannes)
#   CANNES_POLICY   (default: cannes-s3)
#
# Pass --rotate-key to also mint a fresh access key for the app user and print
# it (the app's only credential; enter it under Configure S3 in the app).
#
set -euo pipefail

BUCKET="${CANNES_BUCKET:-cannes-store}"
REGION="${CANNES_REGION:-us-east-1}"
PREFIX="${CANNES_PREFIX:-}"
IAM_USER="${CANNES_IAM_USER:-cannes}"
POLICY_NAME="${CANNES_POLICY:-cannes-s3}"

# Keep this list in sync with the page file keys in lib/main.dart (_pages).
NOTE_FILES=(today.txt backlog.txt archive.txt)

ROTATE_KEY=0
[ "${1:-}" = "--rotate-key" ] && ROTATE_KEY=1

log() { printf '\n=== %s ===\n' "$*"; }

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
POLICY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/${POLICY_NAME}"

# Object resource honours the optional prefix, e.g. arn:...:bucket/cannes/*
OBJ_RESOURCE="arn:aws:s3:::${BUCKET}/${PREFIX}*"
BUCKET_RESOURCE="arn:aws:s3:::${BUCKET}"

POLICY_DOC="$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "CannesObjects",
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject"],
      "Resource": "${OBJ_RESOURCE}"
    },
    {
      "Sid": "CannesList",
      "Effect": "Allow",
      "Action": ["s3:ListBucket"],
      "Resource": "${BUCKET_RESOURCE}"
    }
  ]
}
EOF
)"

ensure_bucket() {
  log "bucket: ${BUCKET} (${REGION})"
  if aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1; then
    echo "exists"
  else
    if [ "$REGION" = "us-east-1" ]; then
      aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
    else
      aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
        --create-bucket-configuration LocationConstraint="$REGION" >/dev/null
    fi
    echo "created"
  fi
  # Always reconcile: keep the bucket private.
  aws s3api put-public-access-block --bucket "$BUCKET" \
    --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
  echo "public access blocked"
}

ensure_policy() {
  log "policy: ${POLICY_NAME}"
  local tmp
  tmp="$(mktemp)"
  printf '%s' "$POLICY_DOC" >"$tmp"
  if aws iam get-policy --policy-arn "$POLICY_ARN" >/dev/null 2>&1; then
    # Skip the update entirely if the live default version already matches the
    # desired document (avoids churning policy versions on every run).
    local default_ver current
    default_ver="$(aws iam get-policy --policy-arn "$POLICY_ARN" \
      --query 'Policy.DefaultVersionId' --output text)"
    current="$(aws iam get-policy-version --policy-arn "$POLICY_ARN" \
      --version-id "$default_ver" --query 'PolicyVersion.Document' --output json)"
    if [ "$(printf '%s' "$current" | jq -S .)" = "$(printf '%s' "$POLICY_DOC" | jq -S .)" ]; then
      echo "up to date"
      rm -f "$tmp"
      return
    fi
    # A managed policy keeps at most 5 versions; prune the oldest non-default
    # one before adding a new default version.
    local versions count oldest
    versions="$(aws iam list-policy-versions --policy-arn "$POLICY_ARN" \
      --query 'Versions[?IsDefaultVersion==`false`].VersionId' --output text)"
    count="$(printf '%s' "$versions" | wc -w | tr -d ' ')"
    if [ "$count" -ge 4 ]; then
      oldest="$(printf '%s' "$versions" | tr '\t' '\n' | tail -1)"
      aws iam delete-policy-version --policy-arn "$POLICY_ARN" --version-id "$oldest"
    fi
    aws iam create-policy-version --policy-arn "$POLICY_ARN" \
      --policy-document "file://$tmp" --set-as-default >/dev/null
    echo "updated (new default version)"
  else
    aws iam create-policy --policy-name "$POLICY_NAME" \
      --policy-document "file://$tmp" >/dev/null
    echo "created"
  fi
  rm -f "$tmp"
}

ensure_user() {
  log "iam user: ${IAM_USER}"
  if aws iam get-user --user-name "$IAM_USER" >/dev/null 2>&1; then
    echo "exists"
  else
    aws iam create-user --user-name "$IAM_USER" >/dev/null
    echo "created"
  fi
  # attach-user-policy is idempotent.
  aws iam attach-user-policy --user-name "$IAM_USER" --policy-arn "$POLICY_ARN"
  echo "policy attached"
}

seed_notes() {
  log "seed note files (prefix='${PREFIX}')"
  for f in "${NOTE_FILES[@]}"; do
    local key="${PREFIX}${f}"
    if aws s3api head-object --bucket "$BUCKET" --key "$key" >/dev/null 2>&1; then
      echo "exists:  ${key}"
    else
      printf '' | aws s3 cp - "s3://${BUCKET}/${key}" \
        --content-type 'text/plain; charset=utf-8' >/dev/null
      echo "seeded:  ${key}"
    fi
  done
}

rotate_key() {
  log "rotating access key for ${IAM_USER}"
  # Delete existing keys (an IAM user may hold at most 2) so a fresh one fits.
  for kid in $(aws iam list-access-keys --user-name "$IAM_USER" \
      --query 'AccessKeyMetadata[].AccessKeyId' --output text); do
    aws iam delete-access-key --user-name "$IAM_USER" --access-key-id "$kid"
    echo "deleted old key ${kid}"
  done
  aws iam create-access-key --user-name "$IAM_USER" \
    --query 'AccessKey.[AccessKeyId,SecretAccessKey]' --output text |
    awk '{printf "\nEnter these under Configure S3 in the app:\n  Access key ID:     %s\n  Secret access key: %s\n", $1, $2}'
}

ensure_bucket
ensure_policy
ensure_user
seed_notes
[ "$ROTATE_KEY" -eq 1 ] && rotate_key

log "done"
echo "bucket=${BUCKET} region=${REGION} prefix='${PREFIX}' user=${IAM_USER}"
