#!/usr/bin/env bash
# Run dashboard against a deployed AWS API.
set -euo pipefail
cd "$(dirname "$0")/../dashboard"

if [[ -z "${VITE_API_ENDPOINT:-}" ]]; then
  if command -v terraform >/dev/null && [[ -d "../terraform/.terraform" ]]; then
    VITE_API_ENDPOINT="$(cd ../terraform && terraform output -raw api_endpoint 2>/dev/null || true)"
    export VITE_API_ENDPOINT
  fi
fi

if [[ -z "${VITE_API_ENDPOINT:-}" ]]; then
  echo "VITE_API_ENDPOINT is not set. Either deploy first or export it manually:"
  echo "  export VITE_API_ENDPOINT=https://xxx.execute-api.us-east-1.amazonaws.com"
  exit 1
fi

echo "Using API: $VITE_API_ENDPOINT"
[[ ! -d node_modules ]] && npm install
npm run dev
