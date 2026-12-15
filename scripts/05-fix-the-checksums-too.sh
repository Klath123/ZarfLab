#!/usr/bin/env bash
# Test 4: a smarter attacker. Change one byte like test 3, but ALSO
# update checksums.txt and the aggregateChecksum in zarf.yaml so all the
# hashes match again.
# Expected: checksums now pass, but the signature fails, because the
# signature covers zarf.yaml (which holds the aggregateChecksum).
cd "$(dirname "$0")/.." && source scripts/common.sh

unpack "$WORK/t4"
cd "$WORK/t4"
BLOB="images/blobs/sha256/$(ls images/blobs/sha256/ | head -1)"
printf '.' >> "$BLOB"

NEW=$(sha256sum "$BLOB" | cut -d' ' -f1)
sed -i "s|^[0-9a-f]* $BLOB\$|$NEW $BLOB|" checksums.txt
AGG=$(sha256sum checksums.txt | cut -d' ' -f1)
sed -i "s|aggregateChecksum: .*|aggregateChecksum: $AGG|" zarf.yaml
echo "changed $BLOB and fixed checksums.txt + aggregateChecksum"
cd - >/dev/null

repack "$WORK/t4" out/t4-fixed-checksums.tar.zst
run "$ZARF" package verify out/t4-fixed-checksums.tar.zst --key "$GOOD_KEY"
