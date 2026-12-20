#!/bin/sh
# Builds "Omega Diagnose.app" next to this script.
set -e
cd "$(dirname "$0")"
swift build -c release --product OmegaDiagApp
app="Omega Diagnose.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/OmegaDiagApp "$app/Contents/MacOS/OmegaDiagApp"
mkdir -p "$app/Contents/Resources"
# Display font and icon are shared with the iPad and iPhone apps.
cp -R iPad/Shared/Fonts "$app/Contents/Resources/Fonts"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cat > "$app/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Omega Diagnose</string>
    <key>CFBundleDisplayName</key><string>Omega Diagnose</string>
    <key>CFBundleIdentifier</key><string>local.omegadiag</string>
    <key>CFBundleExecutable</key><string>OmegaDiagApp</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>CFBundleDevelopmentRegion</key><string>de</string>
    <key>CFBundleLocalizations</key><array><string>de</string><string>en</string><string>ru</string></array>
</dict>
</plist>
EOF
codesign --force --sign - "$app"
echo "Fertig: $app"
