#!/usr/bin/env bash
# Packs the API and deploys it to its Function App. Needs an Azure sign-in.
# Usage: deploy.sh <resource group> <function app>
set -euo pipefail
cd "$(dirname "$0")/.."
npm ci --omit=dev --no-audit --no-fund
zip_file="$(mktemp -d)/api.zip"
zip -qr "$zip_file" host.json package.json package-lock.json src node_modules
# Once the app is connected to the site it refuses direct visits, so the CLI's own health check
# fails after a good deploy. check-live.sh tests the real site instead.
if ! out=$(az functionapp deployment source config-zip -g "$1" -n "$2" --src "$zip_file" -o none 2>&1); then
  echo "$out"
  echo "$out" | grep -q "Deployment was successful" || exit 1
fi
echo "API code deployed."
