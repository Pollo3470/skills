#!/usr/bin/env bash

set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT_DIR=$(cd "$TEST_DIR/../../skills/pr-ai-review-loop/scripts" && pwd)

fail=0
check() {
  local label="$1" snapshot="$2" rounds="$3" expected="$4" got
  got=$(jq -rn -L "$SCRIPT_DIR" --argjson s "$snapshot" --argjson rounds "$rounds" '
    include "signals";
    $s | triage_hint($rounds) | if . == null then "none" elif test("收敛") then "repeat" else "triage" end
  ')
  if [[ "$got" == "$expected" ]]; then
    echo "PASS $label ($got)"
  else
    echo "FAIL $label: expected $expected, got $got" >&2
    fail=1
  fi
}

EMPTY='{"inline_comments_by_user": {}, "coderabbit": {"reviews": []}, "codex": {"reviews": []}}'
NEW_INLINE='{"inline_comments_by_user": {"coderabbitai[bot]": [{"is_new": true, "is_ack": false}]}, "coderabbit": {"reviews": []}, "codex": {"reviews": []}}'
NEW_ACK='{"inline_comments_by_user": {"coderabbitai[bot]": [{"is_new": true, "is_ack": true}, {"is_new": false, "is_ack": false}]}, "coderabbit": {"reviews": []}, "codex": {"reviews": []}}'
NEW_CR_REVIEW='{"inline_comments_by_user": {}, "coderabbit": {"reviews": [{"is_new": true}]}, "codex": {"reviews": []}}'
CODEX_BODY='{"inline_comments_by_user": {}, "coderabbit": {"reviews": []}, "codex": {"reviews": [{"is_new": true, "has_body_finding": true}]}}'
CODEX_PASS='{"inline_comments_by_user": {}, "coderabbit": {"reviews": []}, "codex": {"reviews": [{"is_new": true, "has_body_finding": false}]}}'
NO_INLINE_KEY='{"coderabbit": {"reviews": []}, "codex": {"reviews": []}}'

check "nothing new" "$EMPTY" 0 none
check "missing inline map" "$NO_INLINE_KEY" 0 none
check "only acks and old inline" "$NEW_ACK" 0 none
check "codex review without a body finding" "$CODEX_PASS" 0 none
check "new non-ack inline" "$NEW_INLINE" 0 triage
check "new CodeRabbit review body" "$NEW_CR_REVIEW" 1 triage
check "new Codex body finding" "$CODEX_BODY" 2 triage
check "round 3 adds the convergence reminder" "$NEW_INLINE" 3 repeat

exit "$fail"
