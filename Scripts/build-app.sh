#!/bin/zsh
# Builds build.noindex/Dockiko.app with swift build (no Xcode required), signed ad hoc.
set -euo pipefail
VERSION="0.1.0"
BUILD="1"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# Apple Silicon and Intel in one app when the tools allow it; otherwise only for this Mac.
if swift build -c release --arch arm64 --arch x86_64 2>/dev/null; then
  BINARY="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Dockiko"
else
  echo "Universal build unavailable; building for this Mac's architecture only." >&2
  swift build -c release
  BINARY="$(swift build -c release --show-bin-path)/Dockiko"
fi
echo "Architectures: $(lipo -archs "$BINARY" 2>/dev/null || echo unknown)"
[ -f Resources/AppIcon.icns ] || Scripts/make-icon.sh

# Assemble outside Documents: macOS adds file attributes there that break signing.
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT
APP="$WORK/Dockiko.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BINARY" "$APP/Contents/MacOS/Dockiko"
strip -S -x "$APP/Contents/MacOS/Dockiko"
cp Resources/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Dockiko</string>
  <key>CFBundleDisplayName</key><string>Dockiko</string>
  <key>CFBundleIdentifier</key><string>io.github.catelixs.dockiko</string>
  <key>CFBundleExecutable</key><string>Dockiko</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$BUILD</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>nl</string></array>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>This lets Dockiko empty the Trash when you choose that on My Dock. Only Finder can do it.</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
mkdir -p "$APP/Contents/Resources/en.lproj" "$APP/Contents/Resources/nl.lproj"
echo '/* The texts in Info.plist are English. */' > "$APP/Contents/Resources/en.lproj/InfoPlist.strings"
cat > "$APP/Contents/Resources/nl.lproj/InfoPlist.strings" << 'STRINGS'
"NSAppleEventsUsageDescription" = "Zo kan Dockiko de Prullenmand legen als je dat op Mijn Dock kiest. Alleen Finder kan dat.";
STRINGS
xattr -cr "$APP"
# With an Apple Developer account: SIGN_IDENTITY="Developer ID Application: …". Without one: the family certificate.
if [ -n "${SIGN_IDENTITY:-}" ]; then
  codesign --force --options runtime --entitlements Resources/Dockiko.entitlements --timestamp --sign "$SIGN_IDENTITY" "$APP"
else
  # The one certificate of the Catelixs family in this Mac's keychain, so macOS remembers permissions across updates.
  OWN="$(security find-identity -p codesigning 2>/dev/null | awk '/"Catelixs Self-Signed"/ { print $2; exit }' || true)"
  if [ -z "$OWN" ]; then echo "Note: no \"Catelixs Self-Signed\" certificate, so ad hoc signed." >&2; fi
  codesign --force --options runtime --entitlements Resources/Dockiko.entitlements --sign "${OWN:--}" "$APP"
fi
codesign --verify --strict "$APP"
if grep -rqaF "$HOME" "$APP"; then
  echo "Stopped: the app contains the path of your home folder." >&2
  exit 1
fi
# ".noindex" keeps this build out of Spotlight, so searching finds only the app in Applications.
OUT="$ROOT/build.noindex"; mkdir -p "$OUT"
rm -rf "$OUT/Dockiko.app"
ditto --norsrc --noextattr "$APP" "$OUT/Dockiko.app"
echo "Built $OUT/Dockiko.app"
