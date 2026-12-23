#!/bin/bash
# Double-click this file to build Tede and install it in your Applications folder.
# It needs Apple's free Command Line Tools (it will offer to install them if missing).

cd "$(dirname "$0")" || exit 1

APP_NAME="Tede"
BUNDLE_ID="com.baliomega.tede"
OLD_APP_NAME="Todo"
OLD_BUNDLE_ID="com.baliomega.todo"
LOG="$PWD/build.log"
: > "$LOG"

say() { echo "$@" | tee -a "$LOG"; }

finish() {
  echo
  read -n 1 -s -r -p "Press any key to close this window…"
  echo
  exit "$1"
}

fail() {
  say ""
  say "✗ $1"
  if [ -n "${2:-}" ]; then
    echo "  Last lines of the log:"
    tail -n 25 "$LOG" | sed 's/^/    /'
  fi
  say "  Full details: $LOG"
  echo "BUILD_STATUS=failed" >> "$LOG"
  finish 1
}

clear
say "▸ Installing $APP_NAME"
say "  $(sw_vers -productName) $(sw_vers -productVersion), $(uname -m)"

# 1. Swift compiler
if ! xcrun --find swiftc >/dev/null 2>&1; then
  say ""
  say "Apple's Command Line Tools are needed to build the app (one-time, free)."
  xcode-select --install >/dev/null 2>&1 || true
  fail "Finish the Command Line Tools installer that just opened, then run 'Install Tede' again."
fi
SDK="$(xcrun --sdk macosx --show-sdk-path 2>>"$LOG")" || fail "Couldn't find the macOS SDK."
say "  $(xcrun swiftc --version 2>&1 | head -n 1)"

# 2. Compile
ARCH="$(uname -m)"
BUILD_DIR="$PWD/build"
APP="$BUILD_DIR/$APP_NAME.app"
rm -rf "$BUILD_DIR"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

say "▸ Compiling (about a minute)…"
if ! xcrun swiftc -swift-version 5 -O -parse-as-library \
      -sdk "$SDK" -target "$ARCH-apple-macos13.0" \
      Sources/*.swift -o "$APP/Contents/MacOS/$APP_NAME" >>"$LOG" 2>&1; then
  fail "Compiling failed." showlog
fi

# 3. Bundle + sign (ad-hoc, local only)
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
xattr -cr "$APP" 2>/dev/null || true
codesign --force --sign - "$APP" >>"$LOG" 2>&1 || fail "Code signing failed." showlog

# 4. Install
if [ -w /Applications ]; then
  DEST="/Applications"
else
  DEST="$HOME/Applications"
  mkdir -p "$DEST"
fi
TARGET="$DEST/$APP_NAME.app"

if [ -d "$TARGET" ]; then
  EXISTING_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$TARGET/Contents/Info.plist" 2>/dev/null || true)"
  if [ "$EXISTING_ID" != "$BUNDLE_ID" ]; then
    fail "A different app called $APP_NAME.app is already in $DEST, so I left it alone."
  fi
  say "▸ Replacing the previous version…"
  pkill -f "$TARGET/Contents/MacOS/$APP_NAME" 2>/dev/null && sleep 1
  rm -rf "$TARGET"
fi

cp -R "$APP" "$DEST/" || fail "Couldn't copy the app into $DEST."
say "✓ Installed: $TARGET"

# 5. Remove the earlier "Todo" version (your tasks are carried over to Tede on first launch)
for OLD in "/Applications/$OLD_APP_NAME.app" "$HOME/Applications/$OLD_APP_NAME.app"; do
  if [ -d "$OLD" ]; then
    OLD_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OLD/Contents/Info.plist" 2>/dev/null || true)"
    if [ "$OLD_ID" = "$OLD_BUNDLE_ID" ]; then
      pkill -f "$OLD/Contents/MacOS/$OLD_APP_NAME" 2>/dev/null && sleep 1
      rm -rf "$OLD" && say "✓ Removed the old $OLD_APP_NAME app — your tasks move into Tede"
    fi
  fi
done
echo "BUILD_STATUS=ok" >> "$LOG"
open "$TARGET"
say ""
say "All done — Tede is open. You can find it in Applications, Launchpad or Spotlight."
finish 0
