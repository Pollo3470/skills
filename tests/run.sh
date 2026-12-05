#!/usr/bin/env bash
# Runs every tests/<skill>/test_*.sh with bash; exits non-zero if any fails.
set -uo pipefail
TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
failed=0
for t in "$TESTS_DIR"/*/test_*.sh; do
  name=${t#"$TESTS_DIR"/}
  if output=$(bash "$t" 2>&1); then
    echo "PASS $name"
  else
    echo "FAIL $name"
    printf '%s\n' "$output" | tail -n 20
    failed=1
  fi
done
exit "$failed"
