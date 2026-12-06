#!/usr/bin/env bash
# Checks the skill against two small apps: every flaw in flaws.tsv must still be in
# fixture-app (so the test app stays a real test), its fix must be in fixture-fixed,
# and the skill must have an item with that id. No agent runs here; README.md
# explains the manual agent run. Needs only bash and grep.
set -u
cd "$(dirname "$0")/.." || exit 1
SKILL=skills/supabase-stripe-preflight/SKILL.md
fail=0
while IFS="$(printf '\t')" read -r id file flaw fix; do
  case "$id" in ''|'#'*) continue ;; esac
  if ! grep -qF -- "$flaw" "tests/fixture-app/$file"; then
    echo "FAIL $id: fixture-app/$file no longer contains: $flaw"; fail=1
  elif [ "$fix" != "-" ] && ! grep -qF -- "$fix" "tests/fixture-fixed/$file"; then
    echo "FAIL $id: fixture-fixed/$file does not contain the fix: $fix"; fail=1
  elif ! grep -qE "^- \*\*$id " "$SKILL"; then
    echo "FAIL $id: planted in $file but the skill has no item $id"; fail=1
  else
    echo "ok   $id $file"
  fi
done < tests/flaws.tsv
# The fixed app must not hold the two flaws that are whole files or names.
grep -rqF NEXT_PUBLIC_SUPABASE_SERVICE_ROLE_KEY tests/fixture-fixed && { echo "FAIL S1 fix: service-role key still public in fixture-fixed"; fail=1; }
ls tests/fixture-fixed/.env.local >/dev/null 2>&1 && { echo "FAIL S2 fix: fixture-fixed has .env.local"; fail=1; }
grep -qE '^disallowed-tools: .*Edit.*Write' "$SKILL" || { echo "FAIL skill must disallow Edit and Write"; fail=1; }
grep -q '—' "$SKILL" README.md && { echo "FAIL em dash found"; fail=1; }
[ "$fail" = 0 ] && echo "All $(grep -cE '^[A-Z][0-9]' tests/flaws.tsv) planted flaws are covered."
exit "$fail"
