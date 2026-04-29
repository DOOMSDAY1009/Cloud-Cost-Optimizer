#!/usr/bin/env bash
# One-time setup: Terraform state bucket + DynamoDB lock table.
set -euo pipefail

REGION="${AWS_REGION:-us-east-1}"
BUCKET="${TF_BACKEND_BUCKET:-}"
TABLE="${TF_LOCK_TABLE:-cco-tf-locks}"

if [[ -z "$BUCKET" ]]; then
  echo "Set TF_BACKEND_BUCKET to a globally-unique S3 bucket name." >&2
  exit 1
fi

echo ">> Creating S3 bucket $BUCKET in $REGION"
aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" \
  $( [[ "$REGION" != "us-east-1" ]] && echo "--create-bucket-configuration LocationConstraint=$REGION" )

aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block --bucket "$BUCKET" \
  --public-access-block-configuration "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

echo ">> Creating DynamoDB lock table $TABLE"
aws dynamodb create-table \
  --table-name "$TABLE" \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region "$REGION" 2>/dev/null || echo "  (already exists, skipping)"

echo ">> Done. Use these in CI/local:"
echo "   TF_BACKEND_BUCKET=$BUCKET"
echo "   TF_LOCK_TABLE=$TABLE"
echo "   AWS_REGION=$REGION"
