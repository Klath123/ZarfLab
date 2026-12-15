#!/usr/bin/env bash
# Step 1: build the Scorecard package and sign it with the publisher key.
# Needs internet (it downloads the chart and image). Run this once.
#
# Before this, make the keys (needs a real terminal window):
#   keep keys OUTSIDE this repo, default is ../keys/
cd "$(dirname "$0")/.." && source scripts/common.sh

: "${COSIGN_PASSWORD:?set COSIGN_PASSWORD to the publisher key password}"

run "$ZARF" package create . \
  --signing-key "$PUBLISHER_KEY" \
  --signing-key-pass "$COSIGN_PASSWORD" \
  --output out --confirm
