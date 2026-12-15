#!/usr/bin/env bash
# verify-offline.sh - check a Zarf package before deploying it, with no internet.
#
#   bash verify-offline.sh <package.tar.zst> <publisher.pub>
#
# Steps:
#   1. unpack the package
#   2. check every file against checksums.txt (plain sha256sum, not Zarf)
#   3. check checksums.txt against aggregateChecksum in zarf.yaml
#   4. check an SBOM is included
#   5. check the signature with `zarf package verify --key`
# Prints PASS or FAIL. Exit code is non-zero on any failure.
#
# Steps 2-3 repeat what Zarf already does. I kept them on purpose so the
# hash check doesn't depend only on the Zarf binary you're running.

set -u
PKG="${1:?usage: verify-offline.sh <package.tar.zst> <publisher.pub>}"
KEY="${2:?usage: verify-offline.sh <package.tar.zst> <publisher.pub>}"
ZARF="${ZARF:-zarf}"

fail() { echo "FAIL: $*"; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "[1/5] unpacking $PKG"
"$ZARF" tools archiver decompress "$PKG" "$TMP" --no-color >/dev/null 2>&1 || fail "could not unpack"
[ -f "$TMP/checksums.txt" ] || fail "no checksums.txt in package"
[ -f "$TMP/zarf.yaml" ]     || fail "no zarf.yaml in package"

echo "[2/5] checking files against checksums.txt"
# Zarf writes "<hash> <path>", sha256sum -c wants "<hash>  <path>"
( cd "$TMP" && sed 's/ /  /' checksums.txt | sha256sum -c --quiet - ) || fail "a file does not match checksums.txt"

echo "[3/5] checking checksums.txt against zarf.yaml"
WANT=$(grep -m1 'aggregateChecksum:' "$TMP/zarf.yaml" | awk '{print $2}')
GOT=$(sha256sum "$TMP/checksums.txt" | cut -d' ' -f1)
[ -n "$WANT" ] || fail "no aggregateChecksum in zarf.yaml"
[ "$WANT" = "$GOT" ] || fail "checksums.txt hash is $GOT, zarf.yaml says $WANT"

echo "[4/5] looking for an SBOM"
if [ -f "$TMP/sboms.tar" ]; then echo "      sboms.tar found"; else echo "      WARNING: no sboms.tar (package built with --skip-sbom?)"; fi

echo "[5/5] checking the signature"
"$ZARF" package verify "$PKG" --key "$KEY" --no-color >/dev/null 2>&1 || fail "signature check failed for key $KEY"

echo "PASS: $PKG matches its checksums and is signed by $KEY"
