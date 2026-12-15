# Shared settings for all the test scripts.
# Change these if your paths are different.

set -u

ZARF="${ZARF:-zarf}"                      # path to the zarf binary (v1.1.0)
PKG="out/zarf-package-openssf-scorecard-amd64-5.7.0.tar.zst"
GOOD_KEY="${GOOD_KEY:-../keys/publisher.pub}"  # the real publisher's public key
BAD_KEY="${BAD_KEY:-../keys/attacker.pub}"   # some other key (the "attacker")
PUBLISHER_KEY="${PUBLISHER_KEY:-../keys/publisher.key}"  # private, never commit
ATTACKER_KEY="${ATTACKER_KEY:-../keys/attacker.key}"    # private, never commit
WORK="out/work"                           # scratch folder for unpacked packages

mkdir -p out

# run a command, print it first, and print the exit code after
run() {
  echo "\$ $*"
  "$@" --no-color 2>&1 | grep -v "v1alpha1 packages are deprecated"
  local code=${PIPESTATUS[0]}
  echo "exit code: $code"
  echo
  return 0
}

# unpack the signed package into $1 so we can change files in it
unpack() {
  rm -rf "$1"; mkdir -p "$1"
  "$ZARF" tools archiver decompress "$PKG" "$1" --no-color >/dev/null 2>&1
  chmod -R u+w "$1"
}

# pack a folder back into a .tar.zst package
repack() {
  local dir="$1" out="$2"
  rm -f "$out"
  ( cd "$dir" && "$ZARF" tools archiver compress $(ls) "$OLDPWD/$out" --no-color >/dev/null 2>&1 )
}
