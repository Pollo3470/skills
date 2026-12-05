#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT_DIR=$(cd "$TEST_DIR/../../skills/pr-ai-review-loop/scripts" && pwd)
TESTDATA="$TEST_DIR/testdata"

fail=0
CASES=(
  "has_outside_diff_body|coderabbit_outside_diff_pr1767.txt|true"
  "has_outside_diff_body|coderabbit_inline_review_pr1767.txt|false"
  "codex_body_has_finding|codex_body_finding_pr1727.txt|true"
  "codex_body_has_finding|codex_generic_review_pr1727.txt|false"
)

for tc in "${CASES[@]}"; do
  IFS='|' read -r function fixture expected <<<"$tc"
  got=$(jq -n -L "$SCRIPT_DIR" --rawfile body "$TESTDATA/$fixture" "include \"signals\"; (\$body | $function)")
  if [[ "$got" == "$expected" ]]; then
    echo "PASS $fixture ($function=$got)"
  else
    echo "FAIL $fixture: expected $expected, got $got" >&2
    fail=1
  fi
done

exit "$fail"
