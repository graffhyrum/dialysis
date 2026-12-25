#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PATH="$HOME/.local/bin:$PATH"
if ! command -v blood >/dev/null 2>&1; then
    export PATH="$HOME/.blood/toolchains/v0.0.22:$PATH"
fi

TMP=""
cleanup() { [ -n "$TMP" ] && rm -rf "$TMP"; }
trap cleanup EXIT

if ! (cd "$ROOT" && blood build >/dev/null); then
    echo "FAIL build: blood build failed"
    exit 1
fi
echo "PASS build: built $ROOT/dialysis"

failures=0
OUT="$(mktemp /tmp/opencode/dialysis-demo-out.XXXXXX)"
TMP="$(mktemp -d /tmp/opencode/dialysis-demo.XXXXXX)"
report() {
    if [ "$1" -eq 1 ]; then
        echo "PASS $2"
    else
        echo "FAIL $2: $3"
        cat "$OUT"
        failures=$((failures + 1))
    fi
}

cp -R "$ROOT/demo/clean" "$TMP/clean"
ok=1
detail=""
if (cd "$ROOT" && ./dialysis full "$TMP/clean" >"$OUT" 2>&1); then
    if ! grep -q "9 checks, 0 findings" "$OUT" || grep -q "repaired stepdown" "$OUT"; then
        ok=0; detail="unexpected output"
    fi
else
    ok=0; detail="expected exit 0, got $?"
fi
report "$ok" "clean: full clean copy exits 0 with zero findings and no repair notice" "$detail"

cp -R "$ROOT/demo/violating" "$TMP/violating"
ok=1
detail=""
if (cd "$ROOT" && ./dialysis full "$TMP/violating" >"$OUT" 2>&1); then
    ok=0; detail="expected exit 1, got 0"
else
    status=$?
    if [ "$status" -ne 1 ]; then
        ok=0; detail="expected exit 1, got $status"
    elif ! grep -q "dialysis: repaired stepdown in main.blood" "$OUT" \
        || grep -q ":stepdown:" "$OUT" \
        || ! grep -q ":lint:" "$OUT" \
        || ! grep -q ":module-size:" "$OUT" \
        || ! grep -q ":complexity:" "$OUT"; then
        ok=0; detail="unexpected first-run output"
    fi
fi
if [ "$ok" -eq 1 ]; then
    if (cd "$ROOT" && ./dialysis full "$TMP/violating" >"$OUT" 2>&1); then
        ok=0; detail="second full expected exit 1, got 0"
    elif grep -q "repaired stepdown" "$OUT" || grep -q ":stepdown:" "$OUT"; then
        ok=0; detail="second full was not idempotent"
    fi
fi
report "$ok" "violating: full copy auto-repairs stepdown, reports lint/module-size/complexity, second run is idempotent" "$detail"

cp -R "$ROOT/demo/stepdown-only" "$TMP/stepdown-only"
ok=1
detail=""
if (cd "$ROOT" && ./dialysis full "$TMP/stepdown-only" >"$OUT" 2>&1); then
    if ! grep -q "dialysis: repaired stepdown in main.blood" "$OUT" \
        || ! grep -q "9 checks, 0 findings" "$OUT" \
        || cmp -s "$ROOT/demo/stepdown-only/main.blood" "$TMP/stepdown-only/main.blood"; then
        ok=0; detail="unexpected first-run output or file unchanged"
    fi
else
    ok=0; detail="expected exit 0, got $?"
fi
if [ "$ok" -eq 1 ]; then
    cp "$TMP/stepdown-only/main.blood" "$TMP/stepdown-only.after1"
    if (cd "$ROOT" && ./dialysis full "$TMP/stepdown-only" >"$OUT" 2>&1); then
        if grep -q "repaired stepdown" "$OUT" \
            || ! cmp -s "$TMP/stepdown-only/main.blood" "$TMP/stepdown-only.after1"; then
            ok=0; detail="second full was not idempotent"
        fi
    else
        ok=0; detail="second full expected exit 0, got $?"
    fi
fi
report "$ok" "stepdown-only: full copy exits 0 with repair notice and zero findings, second run leaves file bytes identical" "$detail"

cp -R "$ROOT/demo/cycle" "$TMP/cycle"
cp "$ROOT/demo/cycle/main.blood" "$TMP/cycle.before"
ok=1
detail=""
if (cd "$ROOT" && ./dialysis full "$TMP/cycle" >"$OUT" 2>&1); then
    ok=0; detail="expected exit 1, got 0"
else
    status=$?
    if [ "$status" -ne 1 ]; then
        ok=0; detail="expected exit 1, got $status"
    elif ! grep -q ":stepdown:repair_failed:" "$OUT" \
        || ! cmp -s "$TMP/cycle.before" "$TMP/cycle/main.blood"; then
        ok=0; detail="missing repair_failed finding or file was modified"
    fi
fi
report "$ok" "cycle: full copy exits 1 with stepdown:repair_failed and unchanged file bytes" "$detail"

cp -R "$ROOT/demo/crap" "$TMP/crap"
ok=1
detail=""
if (cd "$TMP/crap" && blood check >/dev/null 2>&1 && blood lint --json >"$OUT" 2>&1); then
    if ! grep -q '"count":0' "$OUT"; then
        ok=0; detail="expected clean lint count"
    fi
else
    ok=0; detail="expected clean blood check and lint"
fi
if [ "$ok" -eq 1 ]; then
    if (cd "$ROOT" && ./dialysis full "$TMP/crap" >"$OUT" 2>&1); then
        ok=0; detail="expected exit 1, got 0"
    else
        status=$?
        if [ "$status" -ne 1 ]; then
            ok=0; detail="expected exit 1, got $status"
        elif ! grep -q ":crap:" "$OUT" || grep -q ":stepdown:" "$OUT" || grep -q ":complexity:" "$OUT"; then
            ok=0; detail="missing :crap: finding or unexpected source finding"
        elif [ -e "$TMP/crap/.blood/dialysis-cov.lcov" ]; then
            if grep -q "$ROOT/demo/crap" "$TMP/crap/.blood/dialysis-cov.lcov"; then
                ok=0; detail="LCOV leaked from repo fixture instead of temp copy"
            fi
        else
            ok=0; detail="missing temp copy LCOV report"
        fi
    fi
fi
report "$ok" "crap: clean blood check/lint, full copy exits 1 with :crap: finding from temp-local LCOV" "$detail"

cp -R "$ROOT/demo/violating" "$TMP/commit"
(
    cd "$TMP/commit" || exit 1
    git init -q
    git config user.email "demo@example.test"
    git config user.name "dialysis demo"
    git add .
    git commit -qm "initial violating fixture"
    echo "pub fn export_eight() -> u64 { 8u64 }" >>main.blood
)
ok=1
detail=""
if (cd "$TMP/commit" && "$ROOT/dialysis" commit . >"$OUT" 2>&1); then
    ok=0; detail="expected exit 1, got 0"
else
    status=$?
    if [ "$status" -ne 1 ]; then
        ok=0; detail="expected exit 1, got $status"
    elif ! grep -q ":lint:" "$OUT" \
        || ! grep -q ":module-size:" "$OUT" \
        || ! grep -q ":complexity:" "$OUT" \
        || grep -q ":stepdown:" "$OUT"; then
        ok=0; detail="unexpected source-check findings"
    fi
fi
report "$ok" "commit: commit mode on temporary git repo copy exits 1 with source-check findings" "$detail"

rm -f "$OUT"
if [ "$failures" -ne 0 ]; then
    echo "DEMO FAILED: $failures scenario(s)"
    exit 1
fi
echo "DEMO PASSED: all scenarios"
