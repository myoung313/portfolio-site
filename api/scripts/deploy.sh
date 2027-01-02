#!/usr/bin/env bash
# Packs the API and deploys it to its Function App. Needs an Azure sign-in.
# Usage: deploy.sh <resource group> <function app>
set -euo pipefail
cd "$(dirname "$0")/.."
npm ci --omit=dev --no-audit --no-fund
zip_file="$(mktemp -d)/api.zip"
zip -qr "$zip_file" host.json package.json package-lock.json src node_modules
# Read the App Insights value from Azure instead of trusting a pasted one. Anything that isn't a
# connection string stops the whole API from starting, which took the site's tools down in Dec 2026.
insights=$(az resource show -g "$1" -n cloudshift-insights --resource-type Microsoft.Insights/components \
  --query properties.ConnectionString -o tsv)
[[ "$insights" == InstrumentationKey=* ]] || { echo "::error::Could not read the App Insights value."; exit 1; }
az functionapp config appsettings set -g "$1" -n "$2" \
  --settings "APPLICATIONINSIGHTS_CONNECTION_STRING=$insights" -o none

# Once the app is connected to the site it refuses direct visits, so the CLI's own health check
# fails after a good deploy. check-live.sh tests the real site instead.
if ! out=$(az functionapp deployment source config-zip -g "$1" -n "$2" --src "$zip_file" -o none 2>&1); then
  echo "$out"
  grep -q "Deployment was successful" <<< "$out" || exit 1
fi
echo "API code deployed."
