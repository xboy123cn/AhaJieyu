#!/bin/bash
# Local dev helper: run xcodebuild with the sandbox flags this machine needs.
# The Mac's CoreSimulator/Xcode sandbox combination rejects SwiftPM manifest
# resolution and macro plugins unless these are disabled.
set -o pipefail
cd "$(dirname "$0")"
ARGS=(
  -IDEPackageSupportDisableManifestSandbox=1
  -IDEPackageSupportDisablePluginExecutionSandbox=1
  OTHER_SWIFT_FLAGS='$(inherited) -disable-sandbox'
  ENABLE_USER_SCRIPT_SANDBOXING=NO
  -project AhaJieyu.xcodeproj
  -scheme AhaJieyu
  -configuration Debug
  -destination 'platform=macOS'
  -derivedDataPath "$PWD/build"
)
xcodebuild "${ARGS[@]}" "$@" 2>&1 | tail -45
