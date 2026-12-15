#!/usr/bin/env bash
# Runs the tests that don't need a cluster, and saves the output to results/.
# Run 01-build-and-sign.sh first.
cd "$(dirname "$0")/.."

bash scripts/02-verify-good-package.sh   | tee results/02-verify-good-package.txt
bash scripts/03-wrong-or-missing-key.sh  | tee results/03-wrong-or-missing-key.txt
bash scripts/04-change-one-byte.sh       | tee results/04-change-one-byte.txt
bash scripts/05-fix-the-checksums-too.sh | tee results/05-fix-the-checksums-too.txt
bash scripts/06-attacker-resigns.sh      | tee results/06-attacker-resigns.txt

echo "Cluster tests (07, 08) are separate - see README."
