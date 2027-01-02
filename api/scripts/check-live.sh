#!/usr/bin/env bash
# Checks that cloudshiftlabs.net's pages and API answer. Saves nothing, and retries for about a minute.
set -uo pipefail
SITE="${1:-https://cloudshiftlabs.net}"
check() { # name, path, expected status, text the answer must contain, extra curl options
  for _ in $(seq 5); do
    # -L: the bare domain redirects to the main one
    code=$(curl -sL -m 20 -o /tmp/body -w '%{http_code}' "${@:5}" "$SITE$2" || true)
    if [ "$code" = "$3" ] && grep -q "$4" /tmp/body; then echo "OK    $1"; return 0; fi
    sleep 12
  done
  echo "::error::$1 failed: $2 answered $code, expected $3"
  echo "  First part of the answer: $(head -c 300 /tmp/body | tr -s '\n ' ' ')"
  curl -sIL -m 20 "$SITE$2" | grep -iE '^(HTTP|location|www-authenticate|server|x-)' | sed 's/^/  /'
  return 1
}
fail=0
check "Home page" / 200 "CloudShift" || fail=1
check "API is running" /api/not-found 404 '"ok":false' || fail=1
check "API reads its storage (leaderboard)" /api/leaderboard 200 '"ok":true' || fail=1
# Without a start time the form pretends to accept the message, as it does for bots. With one,
# an empty form is refused. Nothing is saved or sent either way.
started=$(( ($(date +%s) - 60) * 1000 ))
check "Contact form answers" /api/contact 400 '"errors"' --post301 --post302 --post303 -H 'Content-Type: application/json' -d "{\"startedAt\":$started}" || fail=1
check "Missing pages show the 404 page" /no-such-page-check 404 "<html" || fail=1
exit $fail
