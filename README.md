# zarf-release-verification-lab

[Zarf](https://github.com/zarf-dev/zarf) is an OpenSSF project for shipping software into places with no internet (air-gapped). You build a package that holds everything (manifests, Helm charts, container images), sign it, carry it across, and deploy it.

I wanted to see for myself what protects that package on the way. So I packaged a real OpenSSF project, **[OpenSSF Scorecard](https://github.com/ossf/scorecard) v5.7.0**, signed it, then tried to break it in a few ways and wrote down what Zarf caught and what it didn't.

Everything ran on my laptop: Windows 11, Docker Desktop, a one-node [kind](https://kind.sigs.k8s.io/) cluster, **Zarf v1.1.1** (the current release, out 2026-12-16). I first built the lab on v1.1.0. When v1.1.1 came out I upgraded the cluster with `zarf init`, rebuilt and re-signed the package, and re-ran every test. The results in `results/` are from v1.1.1 and match what v1.1.0 did.

The package ([`zarf.yaml`](zarf.yaml)) holds the Scorecard image, pinned by digest, and a small Kubernetes Job that runs `scorecard version`. That command needs no internet, so it works in the airgap.

## The tests

| # | What I did | What happened | Output |
|---|---|---|---|
| 1 | Verify the untouched package with the right key | Pass. Checksums OK, signature OK | [link](results/02-verify-good-package.txt) |
| 2a | Same package, wrong public key | Refused: `invalid signature` | [link](results/03-wrong-or-missing-key.txt) |
| 2b | Same package, no key at all | Refused: `package was signed with a key; provide --key to verify` | [link](results/03-wrong-or-missing-key.txt) |
| 3 | Add one byte to one image layer | Refused: `expected sha256 ... found ...` | [link](results/04-change-one-byte.txt) |
| 4 | Add the byte, **and** fix `checksums.txt` and `aggregateChecksum` in `zarf.yaml` so every hash matches again | Checksums pass. Signature fails | [link](results/05-fix-the-checksums-too.txt) |
| 5 | Take package 4 and sign it again with the attacker's own key | **Passes** with the attacker's key. Fails with the real one | [link](results/06-attacker-resigns.txt) |
| 6 | Cut the cluster node off from the internet, then deploy | Good package deploys and Scorecard runs (`GitVersion: v5.7.0`). Packages 3 and 4 refused before anything reaches the cluster | [link](results/07-offline-deploy.txt) |
| 7 | **No Zarf:** point the `ghcr.io/ossf/scorecard:v5.7.0` tag on the node at the alpine image | Kubernetes says the pod runs Scorecard. It actually ran Alpine Linux. Nothing noticed | [link](results/08-retag-without-zarf.txt) |
| 7b | Same, but the pod asks for the image by **digest** | The pod doesn't start (`ErrImageNeverPull`) instead of running alpine | [link](results/08-retag-without-zarf.txt) |
| - | My own check script on packages 1, 3, 4 and 5 | PASS, FAIL, FAIL, FAIL | [link](results/verify-offline.txt) |
| 9a | Verify Zarf's own official init package with **no key**, using the signer identity pattern from the docs | Pass. Signed by `zarf-dev/zarf/.github/workflows/release.yml@refs/tags/v1.1.1` | [link](results/09-init-v1.1.1-keyless-verify.txt) |
| 9b | Same, with the exact identity from the v1.1.1 release notes | Pass | [link](results/09-init-v1.1.1-keyless-verify.txt) |
| 9c | Same, but expect a different signer (`github.com/attacker/zarf/...`) | Refused: `expected SAN value ".../attacker/...", got ".../zarf-dev/zarf/..."` | [link](results/09-init-v1.1.1-keyless-verify.txt) |
| 9d | 9b with `--log-format json` | Every log line is JSON except a bare `Verified OK` | [link](results/09-init-v1.1.1-keyless-verify.txt) |

## What I observed

**1. Checksums and the signature do different jobs.**
Inside the package, `checksums.txt` lists a SHA-256 for every file. `zarf.yaml` stores the hash of `checksums.txt` itself (`aggregateChecksum`). The signature (`zarf.bundle.sig`) covers `zarf.yaml`.
So it's a chain: signature → zarf.yaml → checksums.txt → every file.
- Change one file → its checksum breaks (test 3).
- Fix the checksums too → `zarf.yaml` changed, so the signature breaks (test 4).

**2. The checksum check runs first.** In test 3 Zarf stopped at the checksum and never got to the signature.

**3. A signature only proves "signed by whoever has this key."**
Test 5 is the one that stuck with me. The re-signed package is completely valid, just under the attacker's key. So everything comes down to: **where did the person deploying get their public key, and how do they know it's the publisher's?** If the key travels next to the package, an attacker just swaps both. The key (or the expected signer, for keyless signing) has to come from somewhere separate, like the project's repo or docs.

**4. Zarf fails closed.** Wrong key, no key and a broken checksum all stop with exit code 1. When the package says it's signed and you give no key, Zarf refuses instead of skipping the check. The bad packages failed at `unable to load package`, so nothing got half-installed.

**5. Offline deploy really works.** With the node's internet blocked (IPv4 and IPv6), the package deployed and Scorecard ran. Zarf pushes the image from inside the package into its own registry in the cluster, and its webhook rewrites the pod's image:
```
ghcr.io/ossf/scorecard:v5.7.0@sha256:70b1...  ->  127.0.0.1:31999/ossf/scorecard@sha256:70b1...
```
Because I pinned the image by digest, the rewritten image kept the exact same digest. The cluster only pulls from the registry Zarf filled.

**6. Without a check, the image name means nothing.** In test 7, `kubectl` showed `image: ghcr.io/ossf/scorecard:v5.7.0`, but the container was Alpine Linux and `/scorecard` didn't exist. Only `imageID` showed the truth (`docker.io/library/alpine@sha256:...`).

**7. Pinning by digest helps even without Zarf.** In test 7b the same node with the same swapped tag would not run alpine for a pod that asked for the digest. A tag is just a name that can be moved. A digest is the content.

**8. Zarf's webhook got in the way of my "no Zarf" test.** My first try in a normal namespace got rewritten to Zarf's registry and failed, because that image was never in Zarf's registry. I had to label the namespace `zarf.dev/agent=ignore` to show the unprotected case.

**9. Keyless verification checks *who* signed, not just *that* it was signed.** In test 9 there is no key file at all. Zarf checks that the package was signed by a specific GitHub Actions workflow (`zarf-dev/zarf/.github/workflows/release.yml` at tag `v1.1.1`), using the Sigstore trust data built into the binary. When I asked for a different signer it refused and printed both identities. This is the fix for the problem in test 5: the consumer only needs to know the expected identity, which can be published somewhere other than next to the package.
- The download matched the release's `checksums.txt`, but that file itself has no signature on the release page ([zarf-dev/zarf#2704](https://github.com/zarf-dev/zarf/issues/2704)), so the signed package is what actually ties it to Zarf.
- With `--log-format json`, one line is still plain text (`Verified OK`). That matters if a script in the air-gapped site parses the logs ([zarf-dev/zarf#5172](https://github.com/zarf-dev/zarf/issues/5172)).

## How OpenSSF projects publish their releases

I also checked what some projects attach to their latest GitHub release (GitHub API, 2026-12-15):

| Project | Checksums | Signature | SBOM | Provenance file |
|---|---|---|---|---|
| ossf/scorecard v5.7.0 | yes | no | no | **yes** (`multiple.intoto.jsonl`, SLSA) |
| sigstore/cosign v3.1.6 | yes | yes, every file + the checksums file | yes | no |
| kyverno/kyverno v1.20.0 | yes | yes, every file + the checksums file | yes, signed too | no |
| open-policy-agent/opa v1.23.2 | yes, one `.sha256` per binary | no | no | no |
| zarf-dev/zarf v1.1.1 (checked 2026-12-16) | yes | no signature on `checksums.txt` | yes | no |

- cosign and kyverno sign the checksums file, so you verify one signature and then use plain `sha256sum` for the rest.
- Scorecard is the only one with a provenance file, which says how and where the release was built.
- I couldn't find a cosign signature next to the Scorecard image on ghcr.io. It may be signed elsewhere (gcr.io). I didn't check that, so I pinned the digest instead.
- Zarf *packages* can be signed (that's this lab), but the Zarf CLI release page only has unsigned checksums. There's an open issue for this: [zarf-dev/zarf#2704](https://github.com/zarf-dev/zarf/issues/2704).
- I only looked at the files on the release page, not GitHub's separate attestation storage.

## Problems I hit (Windows / Docker Desktop)

- **`zarf tools gen-key` needs a real terminal window.** From a scripted shell the password prompt fails with `Incorrect function`, and setting `COSIGN_PASSWORD` doesn't skip it. There's an open issue for a password flag: [zarf-dev/zarf#4739](https://github.com/zarf-dev/zarf/issues/4739). Still the same in v1.1.1, so for the v1.1.1 run I made both key pairs with `cosign generate-key-pair` (cosign v2.4.1), which reads `COSIGN_PASSWORD`. Zarf uses those keys as they are.
- **`zarf init` failed twice on 4 GB of RAM.** First a seed-registry timeout (control plane unhealthy, fixed with `docker restart zarf-lab-control-plane`), then `etcdserver: request timed out` (fixed by running init again, it's safe to repeat). The image push during deploy also timed out once, then retried and worked.
- **`kind load docker-image` failed** with `content digest ... not found` on Docker Desktop. I pulled images straight on the node with `crictl pull` instead.
- **Blocking only IPv4 isn't an airgap.** My first try still pulled images over IPv6.

## Run it yourself

You need Docker, kind, kubectl, Zarf v1.1.1 and bash (Git Bash works on Windows).

```bash
# 1. two key pairs, kept OUTSIDE this repo
mkdir ../keys && cd ../keys
zarf tools gen-key      # real terminal window only; rename to publisher.key / publisher.pub
zarf tools gen-key      # rename to attacker.key / attacker.pub
# or, from a script:
#   COSIGN_PASSWORD=... cosign generate-key-pair --output-key-prefix publisher
#   COSIGN_PASSWORD=... cosign generate-key-pair --output-key-prefix attacker
cd -

# 2. build and sign the package (needs internet once)
export COSIGN_PASSWORD=...        # publisher key password
bash scripts/01-build-and-sign.sh

# 3. tests 1-5, no cluster needed. Saves output to results/
export ATTACKER_PASSWORD=...      # attacker key password
bash scripts/run-all.sh

# 4. cluster tests
kind create cluster --name zarf-lab
zarf init --confirm
bash scripts/07-offline-deploy.sh      # turns the node's internet off, then back on
bash scripts/08-retag-without-zarf.sh

# 5. keyless check of the official v1.1.1 init package (no key needed)
#    put zarf-init-amd64-v1.1.1.tar.zst + checksums.txt from the v1.1.1 release in one folder
ZARF=/path/to/zarf-v1.1.1 bash scripts/09-verify-init-v1.1.1.sh /path/to/that/folder

# check any package before deploying (plain sha256sum + zarf signature check)
bash scripts/verify-offline.sh out/<package>.tar.zst ../keys/publisher.pub
```

If `zarf` isn't on your PATH, set `ZARF=/path/to/zarf`. Key paths can be changed with `GOOD_KEY`, `BAD_KEY`, `PUBLISHER_KEY` and `ATTACKER_KEY`.

## Files

```
zarf.yaml       the package: OpenSSF Scorecard image + a Job
manifests/      the Job that runs `scorecard version`
scripts/        one script per test, run-all.sh, verify-offline.sh
results/        the real output from my runs
```

No private keys or passwords are in this repo.

## What I want to look at next

- Keyless signing end to end (GitHub Actions → Sigstore), and how to verify it offline with `--trusted-root`.
- A simple, clear way for projects to publish their key or signer identity, since test 5 shows that's where the trust really sits.
- Using upstream evidence when packaging: check Scorecard's own SLSA provenance before putting it into a Zarf package, so the chain starts at the project and not at me.
- Checking that each SBOM in the package matches the image it describes.

I did this while preparing for the OpenSSF mentorship project *"Zarf: Secure Software Delivery for OpenSSF Projects"*.

License: Apache-2.0
