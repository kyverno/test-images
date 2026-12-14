#!/usr/bin/env sh
# Writes an OpenVEX document for one platform image to stdout.
#
# Usage: vex.sh <image@digest> <arch>
#
# For the same made-up vulnerability, amd64 is not_affected and every other
# architecture is affected, so a policy can tell the platforms apart.
set -eu

image="$1"
arch="$2"

if [ "$arch" = "amd64" ]; then
  status='"status": "not_affected", "justification": "vulnerable_code_not_present"'
else
  status='"status": "affected", "action_statement": "No fix is available for this test image."'
fi

cat <<JSON
{
  "@context": "https://openvex.dev/ns/v0.2.0",
  "@id": "https://github.com/kyverno/test-images/multiarch/vex/${arch}",
  "author": "Kyverno test-images",
  "timestamp": "2026-01-01T00:00:00Z",
  "version": 1,
  "statements": [
    {
      "vulnerability": { "name": "CVE-0000-00001" },
      "products": [ { "@id": "${image}" } ],
      ${status}
    }
  ]
}
JSON
