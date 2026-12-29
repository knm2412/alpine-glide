#!/bin/sh
# Builds "build/Alpine Glide.app". Needs only the Xcode Command Line Tools.
set -e
cd "$(dirname "$0")"
swift build -c release --product AlpineGlide
APP="build/Alpine Glide.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/AlpineGlide" "$APP/Contents/MacOS/AlpineGlide"
cp Sources/AlpineGlide/Resources/Shaders.metal docs/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Alpine Glide</string>
<key>CFBundleExecutable</key><string>AlpineGlide</string>
<key>CFBundleIdentifier</key><string>local.alpineglide.lab</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.8.1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force -s - "$APP"
echo "Built $APP"
