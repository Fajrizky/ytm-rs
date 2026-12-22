#!/usr/bin/env bash
# Build, package and sign a debug APK for Aeri on Android (arm64 emulator/device).
# Usage: android/build-apk.sh [--no-build]
set -euo pipefail
cd "$(dirname "$0")/.."
source android/env.sh

if [[ "${1:-}" != "--no-build" ]]; then
    cargo build --target aarch64-linux-android --lib
fi

OUT="$PWD/target/android"
SO="target/aarch64-linux-android/debug/libytm_rs.so"
mkdir -p "$OUT/lib/arm64-v8a"
"$TOOLCHAIN/bin/llvm-strip" --strip-debug -o "$OUT/lib/arm64-v8a/libytm_rs.so" "$SO"
cp "$TOOLCHAIN/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so" "$OUT/lib/arm64-v8a/libc++_shared.so"
ls -lh "$OUT/lib/arm64-v8a/"

aapt2 link -o "$OUT/base.apk" \
    --manifest android/AndroidManifest.xml \
    -I "$ANDROID_HOME/platforms/android-35/android.jar" \
    --min-sdk-version 26 --target-sdk-version 35 \
    --version-code 1 --version-name 0.5.0

(cd "$OUT" && zip -q -r base.apk lib)
zipalign -f -p 4 "$OUT/base.apk" "$OUT/aligned.apk"

KS="$PWD/android/debug.keystore"
if [[ ! -f "$KS" ]]; then
    keytool -genkeypair -keystore "$KS" -alias androiddebugkey -storepass android -keypass android \
        -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
apksigner sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
    --out "$OUT/aeri-debug.apk" "$OUT/aligned.apk"
apksigner verify --print-certs "$OUT/aeri-debug.apk" | head -2
ls -lh "$OUT/aeri-debug.apk"
