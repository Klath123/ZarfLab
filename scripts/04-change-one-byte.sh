#!/usr/bin/env bash
# Test 3: add one byte to one image layer inside the package.
# Nothing else is changed.
# Expected: checksum check fails before the signature is even looked at.
cd "$(dirname "$0")/.." && source scripts/common.sh

unpack "$WORK/t3"
BLOB=$(ls "$WORK/t3/images/blobs/sha256/" | head -1)
echo "changing images/blobs/sha256/$BLOB (adding one '.' at the end)"
printf '.' >> "$WORK/t3/images/blobs/sha256/$BLOB"

repack "$WORK/t3" out/t3-one-byte.tar.zst
run "$ZARF" package verify out/t3-one-byte.tar.zst --key "$GOOD_KEY"
