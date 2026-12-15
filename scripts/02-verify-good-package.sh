#!/usr/bin/env bash
# Test 1: the normal case. Untouched package + the right key.
# Expected: checksum PASSED, signature PASSED, exit code 0.
cd "$(dirname "$0")/.." && source scripts/common.sh

run "$ZARF" package verify "$PKG" --key "$GOOD_KEY"
