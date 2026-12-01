#!/usr/bin/env bash
# Read-only: prints what is actually live in the resource group, as Markdown,
# so main.bicepparam can be checked against it. Changes nothing.
# Usage: infra/scripts/inventory.sh rg-porfolio
set -euo pipefail
RG="${1:-rg-porfolio}"

echo "### Inventory of \`$RG\` (live, read-only)"
echo
echo "| Name | Type | Region | SKU | Kind |"
echo "|---|---|---|---|---|"
az resource list -g "$RG" \
  --query "sort_by([], &type)[].[name, type, location, sku.name || '', kind || '']" -o tsv |
  while IFS=$'\t' read -r name type loc sku kind; do
    echo "| $name | $type | $loc | $sku | $kind |"
  done

echo
echo "#### Storage settings"
echo
echo "| Account | HTTPS only | Min TLS | Public blob access | Shared key access |"
echo "|---|---|---|---|---|"
az storage account list -g "$RG" \
  --query "[].[name, enableHttpsTrafficOnly, minimumTlsVersion, allowBlobPublicAccess, allowSharedKeyAccess]" -o tsv |
  while IFS=$'\t' read -r n https tls pub key; do
    echo "| $n | $https | $tls | ${pub:-not set} | ${key:-not set} |"
  done

echo
echo "#### AI accounts"
echo
echo "| Account | Kind | Custom subdomain |"
echo "|---|---|---|"
az cognitiveservices account list -g "$RG" \
  --query "[].[name, kind, properties.customSubDomainName || '']" -o tsv |
  while IFS=$'\t' read -r n k sub; do
    echo "| $n | $k | ${sub:-none} |"
  done
