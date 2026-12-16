#!/usr/bin/env bash
# Test 9: check the official Zarf v1.1.1 init package with keyless verification.
# No key file is used. The signer is checked by its GitHub Actions identity.
#
#   ZARF=/path/to/zarf-v1.1.1 bash scripts/09-verify-init-v1.1.1.sh <dir>
#
# <dir> must hold zarf-init-amd64-v1.1.1.tar.zst and checksums.txt from
# https://github.com/zarf-dev/zarf/releases/tag/v1.1.1
cd "$(dirname "$0")/.." && source scripts/common.sh

DIR="${1:?usage: 09-verify-init-v1.1.1.sh <dir with init package + checksums.txt>}"
INIT="zarf-init-amd64-v1.1.1.tar.zst"
ISSUER="https://token.actions.githubusercontent.com"
REPO_WF="https://github.com/zarf-dev/zarf/.github/workflows/release.yml"

echo "--- zarf version ---"
"$ZARF" version
echo

echo "--- download matches the release checksums.txt? ---"
WANT=$(grep " $INIT\$" "$DIR/checksums.txt" | cut -d' ' -f1)
GOT=$(sha256sum "$DIR/$INIT" | cut -d' ' -f1)
if [ "$WANT" = "$GOT" ]; then echo "yes ($GOT)"; else echo "NO: release says $WANT, file is $GOT"; fi
echo

echo "--- 9a: identity pattern from the docs ---"
run "$ZARF" package verify "$DIR/$INIT" \
  --certificate-identity-regexp "^$REPO_WF@refs/tags/" \
  --certificate-oidc-issuer "$ISSUER"

echo "--- 9b: exact identity from the v1.1.1 release notes ---"
run "$ZARF" package verify "$DIR/$INIT" \
  --certificate-identity "$REPO_WF@refs/tags/v1.1.1" \
  --certificate-oidc-issuer "$ISSUER"

echo "--- 9c: wrong identity (should fail) ---"
run "$ZARF" package verify "$DIR/$INIT" \
  --certificate-identity "https://github.com/attacker/zarf/.github/workflows/release.yml@refs/tags/v1.1.1" \
  --certificate-oidc-issuer "$ISSUER"

echo "--- 9d: same as 9b with --log-format json: lines that are not JSON ---"
"$ZARF" package verify "$DIR/$INIT" \
  --certificate-identity "$REPO_WF@refs/tags/v1.1.1" \
  --certificate-oidc-issuer "$ISSUER" --log-format json 2>&1 | grep -v '^{' || echo "(none)"
