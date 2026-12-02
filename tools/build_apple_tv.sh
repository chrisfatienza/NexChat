#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../tv/apple"
command -v xcodegen >/dev/null || brew install xcodegen
xcodegen generate
mkdir -p ../../dist
xcodebuild -project NexChatTV.xcodeproj -scheme NexChatTV -configuration Release -sdk appletvsimulator -destination 'generic/platform=tvOS Simulator' -derivedDataPath build ARCHS=arm64 ONLY_ACTIVE_ARCH=YES CODE_SIGNING_ALLOWED=NO build
ditto -c -k --sequesterRsrc --keepParent build/Build/Products/Release-appletvsimulator/NexChatTV.app ../../dist/NexChat-0.4.11-AppleTV-SIMULATOR-arm64.app.zip
xcodebuild -project NexChatTV.xcodeproj -scheme NexChatTV -configuration Release -sdk appletvos -destination 'generic/platform=tvOS' -archivePath build/NexChatTV.xcarchive CODE_SIGNING_ALLOWED=NO archive
ditto -c -k --sequesterRsrc --keepParent build/NexChatTV.xcarchive ../../dist/NexChat-0.4.11-AppleTV-UNSIGNED.xcarchive.zip
