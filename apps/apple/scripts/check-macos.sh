#!/bin/bash
# Run on a Mac with full Xcode selected; no install, signing, or user-data changes.
set -euo pipefail
apple_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
swift test --package-path "$apple_dir"
xcodebuild \
  -project "$apple_dir/EchoTodo.xcodeproj" \
  -scheme EchoTodo \
  -configuration Debug \
  -sdk macosx \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$apple_dir/DerivedData-macOS" \
  CODE_SIGNING_ALLOWED=NO \
  build
