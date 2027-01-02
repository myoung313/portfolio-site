#!/usr/bin/env bash
# Packs the API and deploys it to its Function App. Needs an Azure sign-in.
# Usage: deploy.sh <resource group> <function app>
set -euo pipefail
cd "$(dirname "$0")/.."
npm ci --omit=dev --no-audit --no-fund
zip_file="$(mktemp -d)/api.zip"
zip -qr "$zip_file" host.json package.json package-lock.json src node_modules
az functionapp deployment source config-zip -g "$1" -n "$2" --src "$zip_file" -o none
