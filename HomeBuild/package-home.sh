#!/usr/bin/env bash
# Package the standalone archive without fetching or merging any other IPA.
set -euo pipefail
mv "$archive_path.xcarchive/Products/Applications" Payload
test -d "Payload/LiveContainer.app"
zip -qry "$scheme.ipa" Payload -x '*/.DS_Store' '*/._*'
