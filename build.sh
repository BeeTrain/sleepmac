set -eu
cd "$(dirname "$0")"
mkdir -p build
SDK_PATH=$(xcrun --show-sdk-path)
MAC_APP_PATH="build/Сон Mac.app"
mkdir -p "$MAC_APP_PATH/Contents/MacOS" "$MAC_APP_PATH/Contents/Resources"
for ARCH in arm64 x86_64; do
    xcrun swiftc -swift-version 5 -O -sdk "$SDK_PATH" -target "$ARCH-apple-macos15.0" -module-cache-path build/module-cache Sources/*.swift -o "build/SleepSwitch-$ARCH" -framework AppKit
done
xcrun lipo -create build/SleepSwitch-arm64 build/SleepSwitch-x86_64 -output "$MAC_APP_PATH/Contents/MacOS/SleepSwitch"
cp Info.plist "$MAC_APP_PATH/Contents/Info.plist"
codesign --force --sign - --options runtime --timestamp=none "$MAC_APP_PATH"
codesign --verify --deep --strict "$MAC_APP_PATH"
"$MAC_APP_PATH/Contents/MacOS/SleepSwitch" --validate-bundle
HOST_ARCH=$(uname -m)
xcrun swiftc -swift-version 5 -sdk "$SDK_PATH" -target "$HOST_ARCH-apple-macos15.0" -module-cache-path build/module-cache Sources/SleepControl.swift Tests/CoreTests.swift -o build/CoreTests
build/CoreTests
xcrun swiftc -swift-version 5 -sdk "$SDK_PATH" -target "$HOST_ARCH-apple-macos15.0" -module-cache-path build/module-cache Sources/SleepControl.swift Sources/MoonIcon.swift Sources/AppDelegate.swift Tests/UITests.swift -o build/UITests -framework AppKit
file "$MAC_APP_PATH/Contents/MacOS/SleepSwitch"
