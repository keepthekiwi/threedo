#!/bin/bash
# Builds the app and signs it for the sandbox.
#   scripts/build-app.sh          -> build/ThreeDo.app
#   scripts/build-app.sh release  -> build/ThreeDo.app for Apple silicon and Intel, plus build/ThreeDo.zip
#   scripts/build-app.sh test     -> build/ThreeDoTest.app (separate identifier, saves nothing)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="1.7.3"
FLAGS=(-c release --product ThreeDo)

case "${1:-prod}" in
    release) NAME="ThreeDo"; BUNDLE_ID="local.threedo"; FLAGS+=(--arch arm64 --arch x86_64 --scratch-path .build/universal) ;;
    prod) NAME="ThreeDo"; BUNDLE_ID="local.threedo" ;;
    test) NAME="ThreeDoTest"; BUNDLE_ID="local.threedo.test" ;;
    *) echo "Usage: $0 [prod|release|test]" >&2; exit 2 ;;
esac

swift build "${FLAGS[@]}"
APP="build/$NAME.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$(swift build "${FLAGS[@]}" --show-bin-path)/ThreeDo" "$APP/Contents/MacOS/$NAME"
strip -x "$APP/Contents/MacOS/$NAME"

# App icon, made from the icon of the website. Apple's grid: the shape fills about 80 percent of the canvas.
SET="build/$NAME.iconset"
DOUBLE="@2x"
rm -rf "$SET"
mkdir -p "$SET" "$APP/Contents/Resources"
sips -z 456 456 docs/img/icon.png --out "$SET/base.png" >/dev/null
sips -p 512 512 "$SET/base.png" >/dev/null
for S in 16 32 128 256; do
    sips -z "$S" "$S" "$SET/base.png" --out "$SET/icon_${S}x$S.png" >/dev/null
    sips -z "$((S * 2))" "$((S * 2))" "$SET/base.png" --out "$SET/icon_${S}x$S$DOUBLE.png" >/dev/null
done
mv "$SET/base.png" "$SET/icon_512x512.png"
iconutil -c icns "$SET" -o "$APP/Contents/Resources/ThreeDo.icns"
rm -rf "$SET"

cat >"$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleDisplayName</key><string>ThreeDo</string>
    <key>CFBundleExecutable</key><string>$NAME</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>ThreeDo</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# Sandbox without any further entitlement: no network, no access to files outside its own folder.
ENT="build/$NAME.entitlements"
cat >"$ENT" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>com.apple.security.app-sandbox</key><true/>
</dict>
</plist>
EOF
codesign --force --sign - --entitlements "$ENT" "$APP"
codesign --verify --strict "$APP"
echo "Built: $APP"
if [ "${1:-prod}" = release ]; then
    rm -f build/ThreeDo.zip
    (cd build && zip -qryX ThreeDo.zip ThreeDo.app)
    echo "Packed: build/ThreeDo.zip"
fi
