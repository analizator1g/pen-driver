#!/bin/zsh
# Builds Pen Driver.app next to this script. `./build.sh install` also copies it to /Applications and restarts it.
set -e
cd "$(dirname "$0")"
APP="build/Pen Driver.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -o "$APP/Contents/MacOS/PenDriver" Sources/*.swift
[[ -f Icon/AppIcon.icns ]] || swift Icon/make_icon.swift
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>pl.esportphoto.PenDriver</string>
    <key>CFBundleName</key><string>Pen Driver</string>
    <key>CFBundleExecutable</key><string>PenDriver</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
EOF
# A stable identity keeps macOS privacy permissions across rebuilds; fall back to ad-hoc.
IDENTITY="Pen Driver Local Signing"
if security find-identity -p codesigning | grep -q "$IDENTITY"; then
    codesign --force --sign "$IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi
echo "Built $APP"

if [[ "$1" == "install" ]]; then
    pkill -x PenDriver || true
    sleep 1
    rm -rf "/Applications/Pen Driver.app"
    ditto "$APP" "/Applications/Pen Driver.app"
    open "/Applications/Pen Driver.app"
    echo "Installed to /Applications"
fi
