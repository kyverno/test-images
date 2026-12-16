# multiarch

Multi-arch test images for the Kyverno `ImageValidatingPolicy` fallback that
verifies platform images when an image index has no matching signature or
attestation. For details, see
https://github.com/kyverno/kyverno/issues/19151 and
https://github.com/kyverno/kyverno/pull/19152.

## Published image

- `ghcr.io/kyverno/test-images/multiarch:<tag>`

Each tag is an image index for `linux/amd64` and `linux/arm64`. Each tag is
built with a different `IMAGE_TYPE` build argument, so no two tags share a
digest, and a signature on one tag never applies to another tag.

The images keep the default BuildKit provenance attestation. As a result, each
index also contains attestation manifests with the platform `unknown/unknown`.
Kyverno must skip these manifests when it verifies platform images, so every
tag exercises that path.

## Available tags

All signatures and attestations use cosign v2.4.1 with the key pair whose
public key is [`../cosign/examples/cosign.pub`](../cosign/examples/cosign.pub).
They are stored as `.sig` and `.att` tags.

| Tag | Index digest | `linux/amd64` digest | `linux/arm64` digest |
|-----|--------------|----------------------|----------------------|
| `index-signed` | Signature and SPDX SBOM attestation | Nothing | Nothing |
| `platforms-signed` | Nothing | Signature, SPDX SBOM attestation, and OpenVEX attestation (`not_affected`) | Signature, SPDX SBOM attestation, and OpenVEX attestation (`affected`) |
| `platform-missing` | Nothing | Signature, SPDX SBOM attestation, and OpenVEX attestation (`not_affected`) | Nothing |
| `unsigned` | Nothing | Nothing | Nothing |

The OpenVEX documents come from [`scripts/vex.sh`](scripts/vex.sh). They
describe the made-up vulnerability `CVE-0000-00001`. The amd64 image is
`not_affected` and the arm64 image is `affected`, so a policy can tell which
platform's payload `extractPayload` returned.

## Expected Kyverno results

The following table shows the result of `verifyImageSignatures` and
`verifyAttestationSignatures` with the SBOM attestation, with and without the
optional `arch` argument. The results without `arch` assume the automatic
fallback is turned on with `--enableMultiArchImageVerification=true`. It's off
by default, and then `platforms-signed` and `platform-missing` are denied
without `arch`. Calls with `arch` give the same results either way.

| Tag | Without `arch` | With `arch` `amd64` | With `arch` `arm64` |
|-----|----------------|---------------------|---------------------|
| `index-signed` | Pass (the index verifies) | Pass (the index verifies) | Pass (the index verifies) |
| `platforms-signed` | Pass (every platform image verifies) | Pass | Pass |
| `platform-missing` | Deny (the arm64 image does not verify) | Pass | Deny |
| `unsigned` | Deny | Deny | Deny |

For the OpenVEX attestation on `platforms-signed`,
`extractPayload(image, attestations.vex, "amd64")` returns the
`not_affected` document, and `extractPayload(image, attestations.vex, "arm64")`
returns the `affected` document.

## Sample policies

The [`examples/sample-policies/`](examples/sample-policies/) directory contains
`ImageValidatingPolicy` samples. Each file states its expected results.

- [`ivpol-signatures.yaml`](examples/sample-policies/ivpol-signatures.yaml)
  verifies signatures on the index or on every platform image, with no `arch`.
- [`ivpol-sbom.yaml`](examples/sample-policies/ivpol-sbom.yaml) verifies the
  SPDX SBOM attestation with `verifyAttestationSignatures`.
- [`ivpol-vex-arm64.yaml`](examples/sample-policies/ivpol-vex-arm64.yaml)
  verifies the OpenVEX attestation on the arm64 image and reads it with
  `extractPayload(image, attestations.vex, "arm64")`.

## Verifying images

Run these commands from the repository root. Resolve the index and platform
digests first.

```bash
REPO=ghcr.io/kyverno/test-images/multiarch
KEY=cosign/examples/cosign.pub

INDEX=$(crane digest "$REPO:platforms-signed")
AMD64=$(crane digest --platform linux/amd64 "$REPO:platforms-signed")
ARM64=$(crane digest --platform linux/arm64 "$REPO:platforms-signed")
```

You can also list every manifest in the index, including the `unknown/unknown`
attestation manifests:

```bash
docker buildx imagetools inspect --raw "$REPO:platforms-signed" \
  | jq -r '.manifests[] | "\(.platform.os)/\(.platform.architecture) \(.digest)"'
```

### Platform digests verify

```bash
cosign verify --key "$KEY" "$REPO@$AMD64"
cosign verify --key "$KEY" "$REPO@$ARM64"

cosign verify-attestation --key "$KEY" --type spdxjson "$REPO@$AMD64"
cosign verify-attestation --key "$KEY" --type spdxjson "$REPO@$ARM64"

# Print the VEX status for each platform.
cosign verify-attestation --key "$KEY" --type openvex "$REPO@$AMD64" \
  | jq -r '.payload | @base64d | fromjson | .predicate.statements[0].status'
cosign verify-attestation --key "$KEY" --type openvex "$REPO@$ARM64" \
  | jq -r '.payload | @base64d | fromjson | .predicate.statements[0].status'
```

### The index does not verify

```bash
# Both commands fail with "no signatures found" or "no matching attestations".
cosign verify --key "$KEY" "$REPO@$INDEX"
cosign verify-attestation --key "$KEY" --type spdxjson "$REPO@$INDEX"
```

### Other tags

```bash
# index-signed: the index verifies.
cosign verify --key "$KEY" "$REPO:index-signed"
cosign verify-attestation --key "$KEY" --type spdxjson "$REPO:index-signed"

# platform-missing: amd64 verifies, and arm64 fails.
cosign verify --key "$KEY" "$REPO@$(crane digest --platform linux/amd64 "$REPO:platform-missing")"
cosign verify --key "$KEY" "$REPO@$(crane digest --platform linux/arm64 "$REPO:platform-missing")"
```

## Publishing

The [`.github/workflows/multiarch.yml`](../.github/workflows/multiarch.yml)
workflow builds and pushes each tag, resolves the platform digests from the
index while skipping `unknown/unknown` entries, generates an SPDX SBOM for each
signed digest with syft, and signs and attests by digest. A final step checks
that only the digests listed in the tag table verify. The workflow publishes
only on pushes to `main` and on manual runs, not on pull requests.
