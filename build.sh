#!/bin/zsh
# Builds NotClaw.app next to this script. Needs only Apple's command line tools.
set -e
cd "${0:A:h}"
A=NotClaw.app/Contents
rm -rf NotClaw.app; mkdir -p $A/MacOS $A/Resources
cp -R Resources/ $A/Resources
clang -dynamiclib -fobjc-arc -O2 -arch arm64 -arch arm64e -arch x86_64 -framework Foundation -o $A/Resources/libnowplaying.dylib Helper/nowplaying.m
swiftc -O -swift-version 5 -target arm64-apple-macosx15.0 Sources/*.swift -o $A/MacOS/NotClaw
cat > $A/Info.plist <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.notclaw</string>
<key>CFBundleName</key><string>NotClaw</string>
<key>CFBundleExecutable</key><string>NotClaw</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
<key>NSBluetoothAlwaysUsageDescription</key><string>Connects your AirPods or Echo when you pick them in the notch.</string>
</dict></plist>
P
codesign --force --sign - $A/Resources/libnowplaying.dylib
codesign --force --sign - NotClaw.app
echo "Built $PWD/NotClaw.app"
