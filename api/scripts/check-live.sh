#!/usr/bin/env bash
# Checks that cloudshiftlabs.net's pages and API answer. Reads only, and retries for about 3 minutes.
set -uo pipefail
SITE="${1:-https://cloudshiftlabs.net}"
check() { # name, path, expected status, text the answer must contain
  for _ in $(seq 12); do
    code=$(curl -s -m 20 -o /tmp/body -w '%{http_code}' "$SITE$2" || true)
    if [ "$code" = "$3" ] && grep -q "$4" /tmp/body; then echo "OK    $1"; return 0; fi
    sleep 15
  done
  echo "::error::$1 failed: $2 answered $code, expected $3"; return 1
}
fail=0
check "Home page" / 200 "CloudShift" || fail=1
check "API is running" /api/not-found 404 '"ok":false' || fail=1
check "API reads its storage (leaderboard)" /api/leaderboard 200 '"ok":true' || fail=1
exit $fail
