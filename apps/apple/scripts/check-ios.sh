#!/bin/bash
# Run on a Mac with full Xcode selected; no install, signing, or user-data changes.
set -euo pipefail
apple_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
swift test --package-path "$apple_dir"
xcodebuild \
  -project "$apple_dir/EchoTodo.xcodeproj" \
  -scheme EchoTodo \
  -configuration Debug \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath "$apple_dir/DerivedData" \
  CODE_SIGNING_ALLOWED=NO \
  build
