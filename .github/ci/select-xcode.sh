#!/bin/bash
set -euo pipefail

# The upstream pins are for Apple Silicon. Only change the runner's checkout.
case "$(uname -m)" in
  x86_64) git apply .github/ci/intel-macos.patch ;;
  arm64) ;;
  *) echo "Unsupported Mac architecture" >&2; exit 1 ;;
esac

version=$(python3 -c 'import json; print(json.load(open("versions.json"))["xcode"])')
sudo xcode-select -s "/Applications/Xcode_${version}.app/Contents/Developer"
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
xcrun swiftc --version
df -h .
