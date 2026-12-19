#!/usr/bin/env bash
# Offline tests for bin/canvas-api. curl is replaced by tests/stub-curl, except
# in the last test, which runs real curl against a server on 127.0.0.1.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
API="$ROOT/bin/canvas-api"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

mkdir -p "$WORK/bin"
ln -s "$ROOT/tests/stub-curl" "$WORK/bin/curl"
STUB_PATH="$WORK/bin:$PATH"

export STUB_LOG="$WORK/curl.log"
export CANVAS_TOKEN="test-token-not-real"
export CANVAS_BASE_URL="https://canvas.invalid/"

PASS=0
FAIL=0
ok()   { PASS=$((PASS + 1)); echo "ok   - $1"; }
fail() { FAIL=$((FAIL + 1)); echo "FAIL - $1"; }

# run_api <args...>: runs canvas-api with the stub curl; sets OUT, ERR, RC.
run_api() {
    : >"$STUB_LOG"
    set +e
    OUT="$(PATH="$STUB_PATH" "$API" "$@" 2>"$WORK/err")"
    RC=$?
    set -e
    ERR="$(cat "$WORK/err")"
}

printf '[{"id":7,"name":"Intro &amp; Lab","syllabus_body":"<p>Week 1</p><br>Read <b>ch. 1</b>"}]' >"$WORK/courses.json"
export STUB_RESPONSE="$WORK/courses.json"

# 1. Shorthand builds the right URL and normalizes HTML.
run_api courses
if [[ $RC -eq 0 ]] && grep -q '\[https://canvas.invalid/api/v1/courses?enrollment_state=active&per_page=50&include\[\]=total_scores\]' "$STUB_LOG"; then
    ok "courses hits the courses endpoint (trailing slash stripped)"
else
    fail "courses URL: rc=$RC log=$(cat "$STUB_LOG")"
fi
if [[ "$(jq -r '.[0].name' <<<"$OUT")" == "Intro & Lab" ]] \
    && [[ "$(jq -r '.[0].syllabus_body' <<<"$OUT")" == $'Week 1\n\nRead ch. 1' ]]; then
    ok "HTML entities and tags are normalized"
else
    fail "normalization output: $OUT"
fi

# 2. Every request is a GET and the token is only on stdin, never in argv.
if grep -q '\[--request\] \[GET\]' "$STUB_LOG" \
    && grep -q '^STDIN: Authorization: Bearer test-token-not-real$' "$STUB_LOG" \
    && ! grep -q 'test-token-not-real' <(grep '^ARGS:' "$STUB_LOG"); then
    ok "request is GET; token passed on stdin, not argv"
else
    fail "method/token handling: $(cat "$STUB_LOG")"
fi

# 3. CANVAS_SANITIZE_DISABLE=1 returns the raw body.
CANVAS_SANITIZE_DISABLE=1 run_api courses
if [[ "$OUT" == "$(cat "$WORK/courses.json")" ]]; then
    ok "CANVAS_SANITIZE_DISABLE=1 returns raw output"
else
    fail "raw output: $OUT"
fi

# 4. Course-ID shorthands: argument and COURSE_ID fallback.
run_api assignments 42
if grep -q 'api/v1/courses/42/assignments?' "$STUB_LOG"; then ok "assignments <id>"; else fail "assignments <id>: $(cat "$STUB_LOG")"; fi
COURSE_ID=99 run_api syllabus
if grep -q 'api/v1/courses/99?include\[\]=syllabus_body' "$STUB_LOG"; then ok "syllabus uses COURSE_ID"; else fail "syllabus COURSE_ID: $(cat "$STUB_LOG")"; fi
run_api modules
if [[ $RC -ne 0 && "$ERR" == *"requires a course ID"* ]]; then ok "modules without an ID fails"; else fail "modules without ID: rc=$RC"; fi

# 5. announcements-all asks for the course list, then announcements for each.
run_api announcements-all
if [[ $(grep -c '^ARGS:' "$STUB_LOG") -eq 2 ]] && grep -q 'announcements?context_codes\[\]=course_7&per_page=20' "$STUB_LOG"; then
    ok "announcements-all builds context codes from courses"
else
    fail "announcements-all: $(cat "$STUB_LOG")"
fi

# 6. Raw paths and allowed curl options pass through.
run_api "/api/v1/users/self/todo" -H "Accept: application/json" --retry 2
if [[ $RC -eq 0 ]] && grep -q '\[-H\] \[Accept: application/json\] \[--retry\] \[2\]' "$STUB_LOG"; then
    ok "raw path with allowed curl options"
else
    fail "raw path: rc=$RC err=$ERR log=$(cat "$STUB_LOG")"
fi

# 7. Write attempts, extra URLs and verbose logging are refused before curl runs.
for bad in "-X POST" "-XDELETE" "--request PUT" "-d a=b" "-dfoo" "--data-raw x" "-F f=@x" \
           "-T file" "--json {}" "-v" "--trace-ascii t" "-K cfg" "https://evil.invalid/" "--url evil.invalid"; do
    # shellcheck disable=SC2086  # split each case into separate arguments on purpose
    run_api courses $bad
    if [[ $RC -ne 0 && ! -s "$STUB_LOG" ]]; then
        ok "refused: $bad"
    else
        fail "not refused: $bad (rc=$RC)"
    fi
done

# 8. Missing configuration fails without calling curl.
CANVAS_TOKEN="" run_api courses
if [[ $RC -ne 0 && "$ERR" == *"CANVAS_TOKEN is not set"* && ! -s "$STUB_LOG" ]]; then ok "missing CANVAS_TOKEN"; else fail "missing token: rc=$RC"; fi
CANVAS_BASE_URL="" run_api courses
if [[ $RC -ne 0 && "$ERR" == *"CANVAS_BASE_URL is not set"* ]]; then ok "missing CANVAS_BASE_URL"; else fail "missing base URL: rc=$RC"; fi
run_api nonsense
if [[ $RC -ne 0 && "$ERR" == *"Unknown shorthand"* ]]; then ok "unknown shorthand"; else fail "unknown shorthand: rc=$RC"; fi

# 9. Real curl against a loopback server: header arrives, method is GET.
SERVER_LOG="$WORK/server.log"
coproc SERVER { python3 -u "$ROOT/tests/server.py" "$SERVER_LOG"; }
SERVER_PROC=$SERVER_PID
read -r PORT <&"${SERVER[0]}"
set +e
OUT="$(CANVAS_BASE_URL="http://127.0.0.1:${PORT}" "$API" courses 2>"$WORK/err")"
RC=$?
set -e
wait "$SERVER_PROC" 2>/dev/null || true
if [[ $RC -eq 0 ]] && grep -q '^GET /api/v1/courses?.* auth=Bearer test-token-not-real$' "$SERVER_LOG" \
    && [[ "$(jq -r '.[0].name' <<<"$OUT")" == "Bio & Chem" ]]; then
    ok "real curl sends the token header and a GET"
else
    fail "real curl: rc=$RC err=$(cat "$WORK/err") server=$(cat "$SERVER_LOG" 2>/dev/null)"
fi

echo
echo "$PASS passed, $FAIL failed"
[[ $FAIL -eq 0 ]]
