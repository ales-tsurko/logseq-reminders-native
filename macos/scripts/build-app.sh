#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(dirname "$SCRIPT_DIR")"
APP_NAME="Logseq Reminders"
BUNDLE_ID="com.alextsurko.logseq-reminders"
CONFIG="${1:-release}"

cd "$ROOT"

if [[ ! -f "$ROOT/Resources/AppIcon.icns" ]]; then
  echo "==> Generating app icon..."
  swift "$ROOT/scripts/make-icon.swift"
fi

echo "==> Building ${CONFIG}..."
swift build -c "$CONFIG"

BIN="$ROOT/.build/$CONFIG/LogseqRemindersAgent"
DIST="$ROOT/dist"
APP="$DIST/$APP_NAME.app"

if [[ ! -x "$BIN" ]]; then
  echo "Binary not found: $BIN" >&2
  exit 1
fi

echo "==> Assembling app bundle..."
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/LogseqRemindersAgent"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Signing..."
IDENTITY="${CODESIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
    | grep "Apple Development" \
    | head -1 \
    | sed -E 's/^[[:space:]]*[0-9]+\)[[:space:]]+[A-F0-9]+[[:space:]]+"([^"]+)".*/\1/')"
fi
if [[ -z "$IDENTITY" ]] && security find-identity -v -p codesigning 2>/dev/null | grep -q '"logseq-reminders-native"'; then
  IDENTITY="logseq-reminders-native"
fi
if [[ -n "$IDENTITY" ]]; then
  echo "    Signing with: $IDENTITY"
  codesign --force --deep --sign "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
else
  echo "    No code-signing identity found; using ad-hoc signing."
  echo "    macOS may deny native notifications without a stable identity."
  echo "    Create a local self-signed identity with:"
  echo "      bash $ROOT/scripts/create-signing-cert.sh"
  codesign --force --deep --sign - --identifier "$BUNDLE_ID" "$APP"
fi
codesign --verify --verbose "$APP"

echo ""
echo "Built: $APP"
