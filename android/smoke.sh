#!/usr/bin/env bash
# Install, launch, and exercise Aeri on a connected Android emulator/device,
# capturing PNG screenshots and logs under target/android/smoke/ for UI debugging.
set -euo pipefail
cd "$(dirname "$0")/.."

APK="${1:-target/android/aeri-debug.apk}"
OUT="${ANDROID_SMOKE_OUT:-target/android/smoke}"
PKG="dev.aeri.app"
ACTIVITY="$PKG/android.app.NativeActivity"
QUERY="${ANDROID_SMOKE_QUERY:-daft punk}"

rm -rf "$OUT"
mkdir -p "$OUT"

if [[ ! -f "$APK" ]]; then
    echo "android/smoke.sh: APK not found at $APK" >&2
    exit 1
fi

echo "==> Waiting for Android device..."
adb wait-for-device
adb shell 'while [[ "$(getprop sys.boot_completed)" != "1" ]]; do sleep 1; done'
sleep 5

# Wake screen, unlock keyguard, suppress background ANR popups, and switch to gesture nav.
adb shell input keyevent KEYCODE_WAKEUP || true
adb shell wm dismiss-keyguard || true
adb shell input keyevent 82 || true
adb shell settings put system screen_off_timeout 600000 || true
adb shell settings put secure anr_show_background 0 || true
adb shell cmd overlay enable com.android.internal.systemui.navbar.gestural >/dev/null 2>&1 || true

# Wait for emulator DNS/network readiness so initial Home fetch succeeds instead of showing offline.
echo "==> Waiting for emulator network and DNS..."
for _ in $(seq 1 20); do
    if adb shell ping -c 1 -W 2 music.youtube.com >/dev/null 2>&1; then
        echo "  music.youtube.com reachable"
        break
    fi
    sleep 1
done

# Read display geometry for dynamic touch coordinates.
SIZE_LINE="$(adb shell wm size | tr -d '\r' | tail -n 1)"
DENSITY_LINE="$(adb shell wm density | tr -d '\r' | tail -n 1)"
WIDTH="$(echo "$SIZE_LINE" | sed -E 's/.* ([0-9]+)x([0-9]+).*/\1/')"
HEIGHT="$(echo "$SIZE_LINE" | sed -E 's/.* ([0-9]+)x([0-9]+).*/\2/')"
DPI="$(echo "$DENSITY_LINE" | sed -E 's/.* ([0-9]+).*/\1/')"
WIDTH="${WIDTH:-1080}"
HEIGHT="${HEIGHT:-2400}"
DPI="${DPI:-420}"
echo "==> Display: ${WIDTH}x${HEIGHT} @ ${DPI} dpi"

dp_to_px() {
    python3 -c "print(int(round($1 * $DPI / 160.0)))"
}

dismiss_system_popups() {
    local focus
    focus="$(adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | tr -d '\r' || true)"
    if echo "$focus" | grep -qiE "Application Not Responding|Not Responding|SystemUI|AlertDialog|ResolverActivity"; then
        echo "  dismissing system popup: $focus"
        adb shell am force-stop com.google.android.apps.nexuslauncher >/dev/null 2>&1 || true
        adb shell input keyevent KEYCODE_DPAD_DOWN || true
        adb shell input keyevent KEYCODE_ENTER || true
        adb shell am broadcast -a android.intent.action.CLOSE_SYSTEM_DIALOGS >/dev/null 2>&1 || true
        sleep 1
        adb shell am start -n "$ACTIVITY" >/dev/null 2>&1 || true
        sleep 2
    fi
}

capture() {
    local name="$1"
    local path="$OUT/$name.png"
    dismiss_system_popups
    adb exec-out screencap -p > "$path"
    local size
    size="$(wc -c < "$path" | tr -d ' ')"
    echo "  captured $name.png (${size} bytes)"
}

app_alive() {
    [[ -n "$(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r ')" ]]
}

echo "==> Clearing logcat and installing $APK..."
adb logcat -c || true
adb uninstall "$PKG" >/dev/null 2>&1 || true
adb install -r -g --no-incremental "$APK"

launch_and_wait() {
    echo "==> Launching $ACTIVITY..."
    adb shell am start -W -n "$ACTIVITY" || true
    for _ in $(seq 1 20); do
        if adb logcat -d -s RustStdoutStderr 2>/dev/null | grep -q "gl:"; then
            echo "  Aeri GL surface initialized"
            return 0
        fi
        sleep 1
    done
    return 1
}

if ! launch_and_wait; then
    echo "WARNING: GL surface did not initialize on first launch; retrying once..." >&2
    adb shell am force-stop "$PKG" >/dev/null 2>&1 || true
    adb logcat -c || true
    sleep 2
    launch_and_wait || true
fi

sleep 4
capture "01-launch"

# Wait for insets and initial anonymous Home feed + artwork to load.
sleep 10
capture "02-home"

# Read actual insets reported by src/android_insets.rs.
INSET_LINE="$(adb shell run-as "$PKG" cat files/aeri.log 2>/dev/null | tr -d '\r' | grep 'android insets: left' | tail -n 1 || true)"
if [[ -z "$INSET_LINE" ]]; then
    INSET_LINE="$(adb logcat -d 2>/dev/null | tr -d '\r' | grep 'android insets: left' | tail -n 1 || true)"
fi
TOP_INSET="$(echo "$INSET_LINE" | sed -nE 's/.*top ([0-9]+) .*/\1/p')"
BOT_INSET="$(echo "$INSET_LINE" | sed -nE 's/.*bottom ([0-9]+) px.*/\1/p')"
TOP_INSET="${TOP_INSET:-$(dp_to_px 32)}"
BOT_INSET="${BOT_INSET:-$(dp_to_px 24)}"
echo "==> Detected insets: top=${TOP_INSET}px bottom=${BOT_INSET}px (${INSET_LINE:-fallback})"

# Coordinates derived from src/ui/shell.rs:
# - Bottom nav bar: 56 dp tall directly above bottom inset, 4 equal tabs.
# - Top bar: 44 dp touch targets directly below top inset; menu button on the left, search box center-right.
TAB_Y=$(( HEIGHT - BOT_INSET - $(dp_to_px 28) ))
TAB_HOME_X=$(( WIDTH / 8 ))
TAB_EXPLORE_X=$(( WIDTH * 3 / 8 ))
TAB_LIBRARY_X=$(( WIDTH * 5 / 8 ))
TAB_JAM_X=$(( WIDTH * 7 / 8 ))

TOP_BAR_Y=$(( TOP_INSET + $(dp_to_px 28) ))
MENU_X="$(dp_to_px 28)"
SEARCH_X=$(( WIDTH * 65 / 100 ))

if app_alive; then
    dismiss_system_popups

    echo "==> Scrolling Home feed..."
    adb shell input swipe $(( WIDTH / 2 )) $(( HEIGHT * 70 / 100 )) $(( WIDTH / 2 )) $(( HEIGHT * 25 / 100 )) 350
    sleep 2
    capture "03-home-scrolled"

    echo "==> Tapping Explore tab (${TAB_EXPLORE_X}, ${TAB_Y})..."
    adb shell input tap "$TAB_EXPLORE_X" "$TAB_Y"
    sleep 5
    capture "04-explore"

    echo "==> Tapping Library tab (${TAB_LIBRARY_X}, ${TAB_Y})..."
    adb shell input tap "$TAB_LIBRARY_X" "$TAB_Y"
    sleep 3
    capture "05-library"

    echo "==> Tapping Listen Together tab (${TAB_JAM_X}, ${TAB_Y})..."
    adb shell input tap "$TAB_JAM_X" "$TAB_Y"
    sleep 3
    capture "06-jam"

    echo "==> Returning to Home and opening sidebar drawer (${MENU_X}, ${TOP_BAR_Y})..."
    adb shell input tap "$TAB_HOME_X" "$TAB_Y"
    sleep 2
    adb shell input tap "$MENU_X" "$TOP_BAR_Y"
    sleep 2
    capture "07-drawer"

    echo "==> Closing drawer and testing Search (${SEARCH_X}, ${TOP_BAR_Y})..."
    # Tap scrim on the far right to dismiss the overlay drawer.
    adb shell input tap $(( WIDTH * 90 / 100 )) $(( HEIGHT / 2 ))
    sleep 1
    adb shell input tap "$SEARCH_X" "$TOP_BAR_Y"
    sleep 1
    ENCODED_QUERY="${QUERY// /%s}"
    adb shell input text "$ENCODED_QUERY"
    sleep 1
    adb shell input keyevent KEYCODE_ENTER
    sleep 6
    capture "08-search"
else
    echo "WARNING: $PKG process exited before UI walkthrough completed!" >&2
fi

echo "==> Collecting logs and window diagnostics..."
{
    echo "size: $SIZE_LINE"
    echo "density: $DENSITY_LINE"
    echo "insets_log: ${INSET_LINE:-none}"
    echo "pid: $(adb shell pidof "$PKG" 2>/dev/null | tr -d '\r' || echo none)"
    echo "--- current focus ---"
    adb shell dumpsys window 2>/dev/null | grep -E 'mCurrentFocus|mFocusedApp' | tr -d '\r' || true
    echo "--- app data files ---"
    adb shell run-as "$PKG" ls -la files 2>&1 || true
    echo "--- screenshot hashes ---"
    sha256sum "$OUT"/*.png || true
} > "$OUT/window-info.txt"

adb shell run-as "$PKG" cat files/aeri.log > "$OUT/aeri.log" 2>&1 || true
adb logcat -d -s RustStdoutStderr AndroidRuntime DEBUG libc NativeActivity > "$OUT/logcat-rust.txt" || true
adb logcat -d | tail -n 1500 > "$OUT/logcat-full.txt" || true

echo "==> RustStdoutStderr / crash log tail:"
tail -n 80 "$OUT/logcat-rust.txt" || true

echo "==> aeri.log tail:"
tail -n 60 "$OUT/aeri.log" || true

echo "==> Captured files:"
ls -lh "$OUT/"
sha256sum "$OUT"/*.png || true

if ! app_alive; then
    echo "ERROR: $PKG is not running at end of smoke test (crash detected)." >&2
    exit 1
fi
echo "==> Android smoke test completed successfully."
