# Cross-platform Android NDK/SDK environment for building Aeri (macOS & Linux).
# Defaults to arm64-v8a; set ANDROID_ABI=x86_64 for x86_64 emulators (e.g. GitHub Actions).

_host_os="$(uname -s)"
case "$_host_os" in
    Darwin)
        _default_sdk="$HOME/Library/Android/sdk"
        _host_tag="darwin-x86_64"
        ;;
    Linux)
        if [[ -d "/usr/local/lib/android/sdk" ]]; then
            _default_sdk="/usr/local/lib/android/sdk"
        elif [[ -d "/opt/android-sdk" ]]; then
            _default_sdk="/opt/android-sdk"
        else
            _default_sdk="$HOME/Android/Sdk"
        fi
        _host_tag="linux-x86_64"
        ;;
    *)
        echo "android/env.sh: unsupported host OS: $_host_os" >&2
        return 1 2>/dev/null || exit 1
        ;;
esac

export ANDROID_HOME="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$_default_sdk}}"

if [[ -z "${ANDROID_NDK_HOME:-}" || ! -d "${ANDROID_NDK_HOME:-}" ]]; then
    if [[ -n "${ANDROID_NDK_LATEST_HOME:-}" && -d "${ANDROID_NDK_LATEST_HOME}" ]]; then
        ANDROID_NDK_HOME="$ANDROID_NDK_LATEST_HOME"
    elif [[ -n "${ANDROID_NDK_ROOT:-}" && -d "${ANDROID_NDK_ROOT}" ]]; then
        ANDROID_NDK_HOME="$ANDROID_NDK_ROOT"
    elif [[ -d "$ANDROID_HOME/ndk/28.2.13676358" ]]; then
        ANDROID_NDK_HOME="$ANDROID_HOME/ndk/28.2.13676358"
    elif [[ -d "$ANDROID_HOME/ndk" ]]; then
        ANDROID_NDK_HOME="$(ls -1d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -n 1)"
    fi
fi
export ANDROID_NDK_HOME
export ANDROID_NDK_ROOT="$ANDROID_NDK_HOME"

if [[ -z "${ANDROID_NDK_HOME:-}" || ! -d "$ANDROID_NDK_HOME" ]]; then
    echo "android/env.sh: Android NDK not found under $ANDROID_HOME/ndk" >&2
    return 1 2>/dev/null || exit 1
fi

export TOOLCHAIN="$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/$_host_tag"

if [[ -d "$ANDROID_HOME/build-tools/35.0.0" ]]; then
    _build_tools="$ANDROID_HOME/build-tools/35.0.0"
else
    _build_tools="$(ls -1d "$ANDROID_HOME"/build-tools/* 2>/dev/null | sort -V | tail -n 1)"
fi
export ANDROID_BUILD_TOOLS="$_build_tools"

export PATH="$TOOLCHAIN/bin:$ANDROID_BUILD_TOOLS:$ANDROID_HOME/platform-tools:$PATH"
export API="${API:-26}"

case "${ANDROID_ABI:-arm64-v8a}" in
    arm64-v8a|aarch64|aarch64-linux-android)
        export ANDROID_ABI="arm64-v8a"
        export RUST_TARGET="aarch64-linux-android"
        export NDK_TRIPLE="aarch64-linux-android"
        export CC_aarch64_linux_android="$TOOLCHAIN/bin/aarch64-linux-android$API-clang"
        export CXX_aarch64_linux_android="$TOOLCHAIN/bin/aarch64-linux-android$API-clang++"
        export AR_aarch64_linux_android="$TOOLCHAIN/bin/llvm-ar"
        export RANLIB_aarch64_linux_android="$TOOLCHAIN/bin/llvm-ranlib"
        export CARGO_TARGET_AARCH64_LINUX_ANDROID_LINKER="$TOOLCHAIN/bin/aarch64-linux-android$API-clang"
        ;;
    x86_64|x86_64-linux-android)
        export ANDROID_ABI="x86_64"
        export RUST_TARGET="x86_64-linux-android"
        export NDK_TRIPLE="x86_64-linux-android"
        export CC_x86_64_linux_android="$TOOLCHAIN/bin/x86_64-linux-android$API-clang"
        export CXX_x86_64_linux_android="$TOOLCHAIN/bin/x86_64-linux-android$API-clang++"
        export AR_x86_64_linux_android="$TOOLCHAIN/bin/llvm-ar"
        export RANLIB_x86_64_linux_android="$TOOLCHAIN/bin/llvm-ranlib"
        export CARGO_TARGET_X86_64_LINUX_ANDROID_LINKER="$TOOLCHAIN/bin/x86_64-linux-android$API-clang"
        ;;
    *)
        echo "android/env.sh: unsupported ANDROID_ABI: ${ANDROID_ABI}" >&2
        return 1 2>/dev/null || exit 1
        ;;
esac

export BINDGEN_EXTRA_CLANG_ARGS="--target=${NDK_TRIPLE}${API} --sysroot=$TOOLCHAIN/sysroot"

