#!/bin/bash
# Publica BreadCompanion.ipa (del job release-build) como la release "latest", que el NAS
# (ios-signer) firma e instala en el iPhone. BUILD_NUMBER es el número con el que se compiló esa
# .ipa, que no siempre es el de este run (ver ci-gate.sh).
set -euo pipefail

gh release delete latest --yes --cleanup-tag 2>/dev/null || true
gh release create latest BreadCompanion.ipa BreadCompanion.ipa.sha256 \
    --title "Build $BUILD_NUMBER" \
    --notes "Commit $GITHUB_SHA" \
    --target "$GITHUB_SHA"
