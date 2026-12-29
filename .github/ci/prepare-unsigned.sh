#!/bin/bash
set -euo pipefail

# The pinned rules_apple requests a profile even when signing is disabled.
# Use a CI-only copy so signed builds keep the upstream rules unchanged.
rules=build-system/bazel-rules/rules_apple
test -f "$rules/apple/internal/ios_rules.bzl"
mkdir "${rules}_unsigned"
git -C "$rules" archive HEAD | tar -xf - -C "${rules}_unsigned"
git apply .github/ci/unsigned-device.patch

# Make.py still reads the template to populate the app's build metadata.
printf '\nbuild --//Telegram:disableProvisioningProfiles\nbuild --features=disable_legacy_signing\n' >> .bazelrc
