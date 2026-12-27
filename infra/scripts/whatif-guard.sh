#!/usr/bin/env bash
# Safety net for a live site. Reads what-if JSON and fails if Azure would:
#   - delete anything, or
#   - create a core resource (Static Web App, storage account, AI account, DNS zone).
# Creating a core resource means a name or region in main.bicepparam does not match
# what is live, so deploying would build a second copy instead of describing the real one.
# New policy assignments, tables and the monitoring resources are fine to create.
# Usage: whatif-guard.sh whatif.json
set -euo pipefail
FILE="$1"

# Matches policy assignments, anything under a storage account's tableServices, and the
# security monitoring resources in modules/monitoring.bicep
ALLOWED_CREATE='/providers/Microsoft\.Authorization/policyAssignments/|/tableServices/|/providers/Microsoft\.OperationalInsights/workspaces/cloudshift-logs$|/providers/Microsoft\.Insights/(components/cloudshift-insights|actionGroups/site-attack-email|scheduledQueryRules/site-under-attack)$'

summary=$(jq -r '.changes[] | "\(.changeType)\t\(.resourceId)"' "$FILE")
echo "$summary" | awk -F'\t' '{print $1}' | sort | uniq -c | sed 's/^/  /'

deletes=$(echo "$summary" | awk -F'\t' '$1=="Delete"{print $2}')
bad_creates=$(echo "$summary" | awk -F'\t' '$1=="Create"{print $2}' | grep -Ev "$ALLOWED_CREATE" || true)

fail=0
if [ -n "$deletes" ]; then
  echo "::error::what-if wants to DELETE resources. Stopping."; echo "$deletes"; fail=1
fi
if [ -n "$bad_creates" ]; then
  echo "::error::what-if wants to CREATE core resources that should already exist. Check names/regions in infra/main.bicepparam against the Inventory."
  echo "$bad_creates"; fail=1
fi
[ $fail -eq 0 ] && echo "Guard passed: nothing deleted, no core resource re-created."
exit $fail
