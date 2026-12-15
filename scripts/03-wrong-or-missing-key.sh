#!/usr/bin/env bash
# Test 2: untouched package, but the wrong key, or no key at all.
# Expected: both fail. Zarf does not quietly skip the signature check
# when the package says it is signed.
cd "$(dirname "$0")/.." && source scripts/common.sh

echo "--- 2a: wrong key ---"
run "$ZARF" package verify "$PKG" --key "$BAD_KEY"

echo "--- 2b: no key given ---"
run "$ZARF" package verify "$PKG"
