#!/usr/bin/env bash
# ledger.sh: batch creation, kind validation, closed-ledger rule, self-ignoring .afk/.
set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
LEDGER="$TEST_DIR/../../skills/afk-team-workflow/scripts/ledger.sh"

REPO=$(mktemp -d)
trap 'python3 -c "import shutil, sys; shutil.rmtree(sys.argv[1])" "$REPO"' EXIT
git -C "$REPO" init -q

fail() { echo "FAIL: $*" >&2; exit 1; }
run() { bash "$LEDGER" --repo-root "$REPO" "$@"; }

BATCH=$(run --new authorization --scope-issues 3,1,3 --detail "merge" 2>/dev/null)
[[ "$BATCH" =~ ^issues-1-3-[0-9]{8}-[0-9]{6}$ ]] || fail "unexpected batch-id: $BATCH"
[[ -d "$REPO/.afk/$BATCH" ]] || fail "batch directory not reserved"
[[ -z "$(git -C "$REPO" status --porcelain)" ]] || fail ".afk/ is not ignored by git"

jq -e '.scope == {issues: [3, 1]} and .kind == "authorization"' "$REPO/.afk/$BATCH.jsonl" >/dev/null \
  || fail "first line lacks deduplicated scope"

run "$BATCH" decision --issue 1 --detail "split stage" 2>/dev/null
run "$BATCH" gap 2>/dev/null && fail "removed kind 'gap' was accepted"
run "$BATCH" decision --scope-spec 9 2>/dev/null && fail "scope accepted after the first line"

run "$BATCH" closed 2>/dev/null
run "$BATCH" fault --detail late 2>/dev/null && fail "fault appended after closed"
run "$BATCH" decision --detail "user ruling" 2>/dev/null || fail "decision after closed was rejected"

[[ $(wc -l < "$REPO/.afk/$BATCH.jsonl" | tr -d ' ') == 4 ]] || fail "expected 4 ledger lines"

SPEC_BATCH=$(run --new authorization --scope-spec 42 2>/dev/null)
[[ "$SPEC_BATCH" =~ ^spec-42- ]] || fail "unexpected spec batch-id: $SPEC_BATCH"

echo "PASS ledger"
