#!/usr/bin/env bash
# Fast Objective-C syntax check on Linux, without Xcode.
#
# Why: the GitHub macOS runner spends 0-5 minutes in the queue before a build
# even starts, so a typo costs 5+ minutes of wall clock. This script type-checks
# every Objective-C translation unit in ~15 s on the local box using clang plus
# the community iPhoneOS SDK mirror, which is where 95% of our breakage comes
# from (hand-edited C structs, brace/tuple mistakes in the target profile).
#
# Usage:
#   scripts/lint-objc.sh            # check everything
#   scripts/lint-objc.sh path.m ... # check specific files
#
# Env:
#   IPHONEOS_SDK   path to iPhoneOS*.sdk (default: fetched on demand)
#   LINT_ARCH      clang target arch (default arm64e)
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SDK="${IPHONEOS_SDK:-}"
if [ -z "$SDK" ]; then
    for cand in "$ROOT"/build/sdk/iPhoneOS*.sdk "$HOME"/ios-sdk/iPhoneOS*.sdk /home/ubuntu/fun/ios-work/sdk*/iPhoneOS*.sdk; do
        [ -d "$cand" ] && SDK="$cand" && break
    done
fi
if [ -z "$SDK" ]; then
    echo "error: no iPhoneOS SDK found; set IPHONEOS_SDK or run scripts/fetch-sdk.sh" >&2
    exit 2
fi

CLANG="${CLANG:-}"
if [ -z "$CLANG" ]; then
    for cand in clang-18 clang-17 clang; do
        command -v "$cand" >/dev/null 2>&1 && CLANG="$cand" && break
    done
fi
[ -n "$CLANG" ] || { echo "error: clang not found" >&2; exit 2; }

ARCH="${LINT_ARCH:-arm64e}"
TARGET="$ARCH-apple-ios27.0"

if [ "$#" -gt 0 ]; then
    FILES=("$@")
else
    mapfile -t FILES < <(find Cyanide -name '*.m' -not -path '*/build/*' | sort)
fi

LOG="$(mktemp "${TMPDIR:-/tmp}/lint-objc.XXXXXX")"
WARNLOG="$(mktemp "${TMPDIR:-/tmp}/lint-objc-warn.XXXXXX")"
trap 'rm -f "$LOG" "$WARNLOG"' EXIT
PARALLEL="${LINT_PARALLEL:-$(nproc 2>/dev/null || echo 4)}"

# Every directory that holds a private header.
INCLUDES=()
while IFS= read -r dir; do
    INCLUDES+=(-I "$ROOT/$dir")
done < <(find Cyanide -name '*.h' -printf '%h\n' | sort -u)

check_one() {
    local f="$1"
    local out
    local inc=()
    local d
    for d in $LINT_INCLUDES; do inc+=(-I "$d"); done
    if out=$("$CLANG" -fsyntax-only -fobjc-arc -target "$TARGET" \
        -isysroot "$SDK" \
        -F "$SDK/System/Library/Frameworks" \
        -iframework "$SDK/System/Library/SubFrameworks" \
        -I "$ROOT/scripts/lint-include" \
        ${inc[@]+"${inc[@]}"} \
        -Wno-everything \
        "$f" 2>&1); then
        :
    else
        # macOS has a case-insensitive filesystem, so `#import "vm.h"` finds
        # VM.h there. Reproduce that leniency instead of failing the lint.
        local real_errors
        real_errors=$(echo "$out" | grep -E 'error:' || true)
        if [ -n "$real_errors" ]; then
            local case_only=1
            while IFS= read -r missing; do
                [ -z "$missing" ] && continue
                if [ -z "$(find "$ROOT/Cyanide" -iname "$(basename "$missing")" -print -quit)" ]; then
                    case_only=0
                fi
            done < <(echo "$out" | sed -nE "s/.*'([^']+)' file not found.*/\1/p")
            local non_case
            non_case=$(echo "$out" | grep -E 'error:' | grep -v "file not found" || true)
            if [ "$case_only" = "1" ] && [ -z "$non_case" ]; then
                echo "warn $f (case-insensitive include only: $(echo "$out" | sed -nE "s/.*'([^']+)' file not found.*/\1/p" | tr '\n' ' '))" >> "$WARNLOG"
                return 0
            fi
        fi
        echo "FAIL $f"
        echo "$real_errors" | head -10
    fi
}
export WARNLOG
export -f check_one
export CLANG SDK TARGET ROOT
# bash cannot export arrays; pass them through a string.
export LINT_INCLUDES="${INCLUDES[*]}"

printf '%s\n' "${FILES[@]}" | xargs -r -P "$PARALLEL" -I{} bash -c 'check_one "$@"' _ {} > "$LOG" 2>&1 || true
if [ -s "$WARNLOG" ]; then
    cat "$WARNLOG"
fi
fail=0
count=${#FILES[@]}
if [ -s "$LOG" ]; then
    cat "$LOG" >&2
    fail=1
fi

if [ "$fail" -ne 0 ]; then
    echo "lint-objc: ${count} file(s) checked, errors above" >&2
    exit 1
fi
echo "lint-objc: ${count} file(s) OK against $(basename "$SDK")"
