#!/usr/bin/env bash
# Build, package and sign a debug APK for Aeri on Android (arm64-v8a or x86_64).
# Usage: android/build-apk.sh [--abi arm64-v8a|x86_64] [--release] [--no-build]
set -euo pipefail
cd "$(dirname "$0")/.."

NO_BUILD=0
PROFILE="debug"
CARGO_FLAGS=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --no-build) NO_BUILD=1; shift ;;
        --release) PROFILE="release"; CARGO_FLAGS+=(--release); shift ;;
        --abi) export ANDROID_ABI="$2"; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 2 ;;
    esac
done

source android/env.sh

if [[ "$NO_BUILD" -eq 0 ]]; then
    cargo build --locked --target "$RUST_TARGET" --lib "${CARGO_FLAGS[@]}"
fi

OUT="$PWD/target/android"
SO="target/$RUST_TARGET/$PROFILE/libytm_rs.so"
rm -rf "$OUT/lib"
mkdir -p "$OUT/lib/$ANDROID_ABI"
"$TOOLCHAIN/bin/llvm-strip" --strip-debug -o "$OUT/lib/$ANDROID_ABI/libytm_rs.so" "$SO"
cp "$TOOLCHAIN/sysroot/usr/lib/$NDK_TRIPLE/libc++_shared.so" "$OUT/lib/$ANDROID_ABI/libc++_shared.so"
ls -lh "$OUT/lib/$ANDROID_ABI/"

PLATFORM_JAR="$ANDROID_HOME/platforms/android-35/android.jar"
if [[ ! -f "$PLATFORM_JAR" ]]; then
    PLATFORM_JAR="$(ls -1 "$ANDROID_HOME"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n 1)"
fi

rm -f "$OUT/base.apk" "$OUT/aligned.apk"
aapt2 link -o "$OUT/base.apk" \
    --manifest android/AndroidManifest.xml \
    -I "$PLATFORM_JAR" \
    --min-sdk-version "$API" --target-sdk-version 35 \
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
