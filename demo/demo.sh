#!/usr/bin/env bash
set -u

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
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

OUT="$(mktemp)"
if (cd "$ROOT" && ./dialysis full demo/clean >"$OUT" 2>&1); then
    if grep -q "7 checks, 0 findings" "$OUT"; then
        echo "PASS clean: full demo/clean exits 0 with zero findings"
    else
        echo "FAIL clean: unexpected output: $(cat "$OUT")"
        failures=$((failures + 1))
    fi
else
    echo "FAIL clean: expected exit 0, got $?"
    cat "$OUT"
    failures=$((failures + 1))
fi

if (cd "$ROOT" && ./dialysis full demo/violating >"$OUT" 2>&1); then
    echo "FAIL violating: expected exit 1, got 0"
    failures=$((failures + 1))
else
    status=$?
    if [ "$status" -eq 1 ] \
        && grep -q ":lint:" "$OUT" \
        && grep -q ":stepdown:" "$OUT" \
        && grep -q ":module-size:" "$OUT" \
        && grep -q ":complexity:" "$OUT"; then
        echo "PASS violating: full demo/violating exits 1 with lint, stepdown, module-size, complexity findings"
    else
        echo "FAIL violating: expected exit 1 and four checks, got exit $status"
        cat "$OUT"
        failures=$((failures + 1))
    fi
fi

TMP="$(mktemp -d /tmp/opencode/dialysis-demo.XXXXXX)"
cp "$ROOT/demo/violating/package.blood" "$ROOT/demo/violating/blood-lint.json" "$ROOT/demo/violating/main.blood" "$TMP/"
(
    cd "$TMP" || exit 1
    git init -q
    git config user.email "demo@example.test"
    git config user.name "dialysis demo"
    git add .
    git commit -qm "initial violating fixture"
    echo "pub fn export_eight() -> u64 { 8u64 }" >>main.blood
)
if (cd "$TMP" && "$ROOT/dialysis" commit . >"$OUT" 2>&1); then
    echo "FAIL commit: expected exit 1, got 0"
    failures=$((failures + 1))
else
    status=$?
    if [ "$status" -eq 1 ] && grep -q ":stepdown:" "$OUT" && grep -q ":module-size:" "$OUT"; then
        echo "PASS commit: commit mode on changed fixture exits 1 with source-check findings"
    else
        echo "FAIL commit: expected exit 1 and source findings, got exit $status"
        cat "$OUT"
        failures=$((failures + 1))
    fi
fi
rm -f "$OUT"

if [ "$failures" -ne 0 ]; then
    echo "DEMO FAILED: $failures scenario(s)"
    exit 1
fi
echo "DEMO PASSED: all scenarios"
