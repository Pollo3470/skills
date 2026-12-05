#!/usr/bin/env bash
set -euo pipefail

TEST_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT_DIR=$(cd "$TEST_DIR/../../skills/pr-ai-review-loop/scripts" && pwd)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/repo-context.sh"

TMP_ROOT=$(mktemp -d)
trap 'remove_paths "$TMP_ROOT"' EXIT
mkdir -p "$TMP_ROOT/bin" "$TMP_ROOT/tmp" "$TMP_ROOT/repo/docs/agents"
git -C "$TMP_ROOT/repo" init -q
export TMPDIR="$TMP_ROOT/tmp" BOT_CFG_ROOT="$TMP_ROOT"

cat > "$TMP_ROOT/bin/gh" <<'GH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$BOT_CFG_ROOT/requests"
shift
while [[ "${1:-}" == -* ]]; do
  case "$1" in
    -q|--jq) shift 2 ;;
    *) shift ;;
  esac
done
endpoint="${1:-}"
case "$endpoint" in
  'repos/{owner}/{repo}') echo owner/repo ;;
  repos/owner/repo/pulls/42)
    echo '{"number":42,"created_at":"2026-01-01T00:00:00Z","base":{"ref":"main"},"head":{"sha":"head111"}}' ;;
  repos/owner/repo/commits/head111)
    echo '{"sha":"head111","commit":{"committer":{"date":"2026-01-02T00:00:00Z"}}}' ;;
  repos/owner/repo/pulls/42/commits*)
    echo '[{"sha":"head111","commit":{"committer":{"date":"2026-01-02T00:00:00Z"}}}]' ;;
  repos/owner/repo/issues/42/comments*)
    tick=1
    if [[ -f "$BOT_CFG_ROOT/comment_ticks" ]]; then
      tick=$(( $(cat "$BOT_CFG_ROOT/comment_ticks") + 1 ))
    fi
    printf '%s\n' "$tick" > "$BOT_CFG_ROOT/comment_ticks"
    case "${BOT_CFG_SCENARIO:-static}:${tick}" in
      disabled_event:1)
        echo '[]' ;;
      disabled_event:*)
        echo '[{"id":1,"node_id":"C1","user":{"login":"coderabbitai[bot]"},"created_at":"2026-01-03T00:00:00Z","updated_at":"2026-01-03T00:00:00Z","body":"<!-- This is an auto-generated comment: rate limited by coderabbit.ai -->"}]' ;;
      enabled_event:1)
        echo '[]' ;;
      enabled_event:*)
        echo '[{"id":2,"node_id":"C2","user":{"login":"chatgpt-codex-connector[bot]"},"created_at":"2026-01-03T00:01:00Z","updated_at":"2026-01-03T00:01:00Z","body":"Codex Review: Didn\u0027t find any major issues. Reviewed commit: head111"}]' ;;
      *)
        echo '[{"id":1,"node_id":"C1","user":{"login":"coderabbitai[bot]"},"created_at":"2026-01-03T00:00:00Z","updated_at":"2026-01-03T00:00:00Z","body":"<!-- This is an auto-generated comment: rate limited by coderabbit.ai -->"}]' ;;
    esac ;;
  repos/owner/repo/pulls/42/reviews*)
    echo '[{"id":10,"node_id":"R10","user":{"login":"coderabbitai[bot]"},"submitted_at":"2026-01-03T00:00:00Z","state":"COMMENTED","commit_id":"head111","body":"Outside diff range comments (1)"},{"id":11,"node_id":"R11","user":{"login":"chatgpt-codex-connector[bot]"},"submitted_at":"2026-01-03T00:00:00Z","state":"COMMENTED","commit_id":"head111","body":"![P1 Badge](b) real finding"}]' ;;
  repos/owner/repo/pulls/42/comments*)
    echo '[{"id":20,"path":"a.py","commit_id":"head111","created_at":"2026-01-03T00:00:00Z","user":{"login":"coderabbitai[bot]"},"body":"cr inline"},{"id":21,"path":"b.py","commit_id":"head111","created_at":"2026-01-03T00:00:00Z","user":{"login":"chatgpt-codex-connector[bot]"},"body":"codex inline"}]' ;;
  repos/owner/repo/commits/head111/check-runs*)
    echo '{"check_runs":[{"id":30,"name":"ci","app":{"slug":"github-actions"},"status":"completed","conclusion":"success","started_at":"2026-01-02T00:01:00Z","completed_at":"2026-01-02T00:02:00Z"}]}' ;;
  repos/owner/repo/rules/branches/*) echo '[]' ;;
  repos/owner/repo/issues/42/reactions*)
    if [[ "${BOT_CFG_FORBID_REACTIONS:-0}" == "1" ]]; then
      echo "UNEXPECTED_REACTIONS_CALL" >&2; exit 98
    fi
    echo '[]' ;;
  repos/owner/repo/code-scanning/alerts*)
    echo "UNEXPECTED_CODEQL_CALL" >&2; exit 99 ;;
  *) echo '[]' ;;
esac
GH
chmod +x "$TMP_ROOT/bin/gh"
export PATH="$TMP_ROOT/bin:$PATH"

# 1. Codex-only config: CodeQL API must not be called; CodeRabbit must be omitted from index and findings.
cat > "$TMP_ROOT/repo/docs/agents/review-bots.json" <<'JSON'
{
  "bots": {
    "codex": "primary"
  }
}
JSON

: > "$TMP_ROOT/requests"
rm -f "$TMP_ROOT/comment_ticks"
bash "$SCRIPT_DIR/poll.sh" --repo-root "$TMP_ROOT/repo" 42 > "$TMP_ROOT/index.json"
! grep -q 'code-scanning/alerts' "$TMP_ROOT/requests" || { echo "FAIL: poll.sh called code-scanning API when codeql disabled" >&2; exit 1; }
jq -e '
  (has("coderabbit") | not)
  and (has("codeql_checks") | not)
  and (has("security_alerts") | not)
  and has("codex")
  and (.quota_alerts | length == 0)
  and (.inline_new_by_user | keys == ["chatgpt-codex-connector[bot]"])
  and (.triage_hint != null)
' "$TMP_ROOT/index.json" >/dev/null
echo "PASS: poll.sh respects review-bots.json (skips CodeQL API, omits disabled bots)"

# Patch POLL_INTERVAL to 1s in a temp copy so wait.sh runs fast.
sed 's/^POLL_INTERVAL=60$/POLL_INTERVAL=1/' "$SCRIPT_DIR/wait.sh" > "$TMP_ROOT/wait-fast.sh"
cp "$SCRIPT_DIR/repo-context.sh" "$SCRIPT_DIR/signals.jq" "$TMP_ROOT/"

# 2a. wait.sh with Codex-only config: new event from disabled CodeRabbit does NOT wake wait.sh.
: > "$TMP_ROOT/requests"
rm -f "$TMP_ROOT/comment_ticks"
out=$(BOT_CFG_SCENARIO=disabled_event bash "$TMP_ROOT/wait-fast.sh" --repo-root "$TMP_ROOT/repo" 42 --wait-codex --max 4)
! grep -q 'code-scanning/alerts' "$TMP_ROOT/requests" || { echo "FAIL: wait.sh called code-scanning API when codeql disabled" >&2; exit 1; }
probes=$(grep -c 'commits/head111/check-runs' "$TMP_ROOT/requests" || true)
(( probes >= 2 )) || { echo "FAIL: expected >= 2 valid wait.sh probes, got $probes" >&2; exit 1; }
[[ "$out" == WAIT_TIMEOUT* ]] || { echo "FAIL: expected timeout when only disabled bot changed, got: $out" >&2; exit 1; }
echo "PASS: wait.sh ignores new events from disabled bot after valid probes ($probes probes)"

# 2b. wait.sh with Codex-only config: new event from enabled Codex wakes immediately.
: > "$TMP_ROOT/requests"
rm -f "$TMP_ROOT/comment_ticks"
out=$(BOT_CFG_SCENARIO=enabled_event bash "$TMP_ROOT/wait-fast.sh" --repo-root "$TMP_ROOT/repo" 42 --wait-codex --max 5)
[[ "$out" == "WAIT_READY: codex_result" ]] || { echo "FAIL: expected WAIT_READY: codex_result, got: $out" >&2; exit 1; }
echo "PASS: wait.sh wakes on enabled bot event"

# 3. CodeRabbit-only config: skips both CodeQL alerts and Codex-only PR reactions in poll.sh and wait.sh.
cat > "$TMP_ROOT/repo/docs/agents/review-bots.json" <<'JSON'
{
  "bots": {
    "coderabbit": "primary"
  }
}
JSON
: > "$TMP_ROOT/requests"
rm -f "$TMP_ROOT/comment_ticks"
BOT_CFG_FORBID_REACTIONS=1 bash "$SCRIPT_DIR/poll.sh" --repo-root "$TMP_ROOT/repo" 42 > "$TMP_ROOT/cr-index.json"
! grep -q 'issues/42/reactions' "$TMP_ROOT/requests" || { echo "FAIL: poll.sh called reactions API when codex disabled" >&2; exit 1; }
jq -e 'has("coderabbit") and (has("codex") | not) and (has("codeql_checks") | not)' "$TMP_ROOT/cr-index.json" >/dev/null
: > "$TMP_ROOT/requests"
rm -f "$TMP_ROOT/comment_ticks"
out=$(BOT_CFG_FORBID_REACTIONS=1 BOT_CFG_SCENARIO=static bash "$TMP_ROOT/wait-fast.sh" --repo-root "$TMP_ROOT/repo" 42 --max 4)
! grep -q 'issues/42/reactions' "$TMP_ROOT/requests" || { echo "FAIL: wait.sh called reactions API when codex disabled" >&2; exit 1; }
probes=$(grep -c 'commits/head111/check-runs' "$TMP_ROOT/requests" || true)
(( probes >= 2 )) || { echo "FAIL: expected >= 2 valid probes in CodeRabbit-only wait, got $probes" >&2; exit 1; }
[[ "$out" == WAIT_TIMEOUT* ]] || { echo "FAIL: expected timeout in static CodeRabbit-only wait, got: $out" >&2; exit 1; }
echo "PASS: poll.sh and wait.sh skip Codex-only reactions API when codex disabled"

# 4. Malformed review-bots.json fails loudly with exit 2.
printf '{not json\n' > "$TMP_ROOT/repo/docs/agents/review-bots.json"
if bash "$SCRIPT_DIR/poll.sh" --repo-root "$TMP_ROOT/repo" 42 > /dev/null 2> "$TMP_ROOT/bad.err"; then
  echo "FAIL: malformed review-bots.json must fail poll.sh" >&2; exit 1
fi
grep -q 'POLL_ERROR: invalid docs/agents/review-bots.json' "$TMP_ROOT/bad.err"
echo "PASS: malformed review-bots.json fails loudly"
