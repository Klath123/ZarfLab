#!/usr/bin/env bash
# Test 5: the attacker takes the package from test 4 and signs it again
# with THEIR OWN key. Now everything inside is consistent.
# Expected: passes with the attacker's key, fails with the publisher's key.
# So the whole thing comes down to which public key the consumer trusts.
#
# Needs out/t4-fixed-checksums.tar.zst (run 05 first) and
# ATTACKER_PASSWORD for the attacker key.
cd "$(dirname "$0")/.." && source scripts/common.sh

: "${ATTACKER_PASSWORD:?set ATTACKER_PASSWORD to the attacker key password}"

rm -rf out/t5
"$ZARF" package sign out/t4-fixed-checksums.tar.zst \
  --signing-key "$ATTACKER_KEY" --signing-key-pass "$ATTACKER_PASSWORD" \
  --overwrite --output out/t5 --no-color 2>&1 | grep -i "signed successfully"
T5=$(ls out/t5/*.tar.zst)

echo "--- 5a: verify with the attacker's key ---"
run "$ZARF" package verify "$T5" --key "$BAD_KEY"

echo "--- 5b: verify with the real publisher key ---"
run "$ZARF" package verify "$T5" --key "$GOOD_KEY"
