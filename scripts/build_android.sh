#!/usr/bin/env bash
set -euo pipefail

: "${ANDROID_SDK_ROOT:?ANDROID_SDK_ROOT must point to the Android SDK.}"
: "${ANDROID_NDK_ROOT:?ANDROID_NDK_ROOT must point to the Android NDK.}"
: "${JAVA_HOME:?JAVA_HOME must point to a JDK.}"

if [[ -n "${QT_HOST_PATH:-}" && -d "$QT_HOST_PATH" ]]; then
    qt_host_icu_dirs=()
    mapfile -t qt_host_icu_dirs < <(
        find "$QT_HOST_PATH" \( -type f -o -type l \) -name 'libicu*.so*' -printf '%h\n' | sort -u
    )
    for library_dir in "${qt_host_icu_dirs[@]}"; do
        LD_LIBRARY_PATH="$library_dir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
    done
    export LD_LIBRARY_PATH
fi

if ! command -v qmake >/dev/null 2>&1; then
    echo "qmake was not found in PATH; install and select a Qt Android kit." >&2
    exit 1
fi

androiddeployqt="$(command -v androiddeployqt || true)"
if [[ -z "$androiddeployqt" && -n "${QT_HOST_PATH:-}" && -x "$QT_HOST_PATH/bin/androiddeployqt" ]]; then
    androiddeployqt="$QT_HOST_PATH/bin/androiddeployqt"
fi
if [[ -z "$androiddeployqt" ]]; then
    echo "androiddeployqt was not found in PATH or QT_HOST_PATH/bin." >&2
    exit 1
fi

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
build_dir="$repository_root/build-android"
android_abi="${ANDROID_ABI:-arm64-v8a}"
android_api_level="${ANDROID_API_LEVEL:-35}"

mkdir -p "$build_dir"
cd "$build_dir"

qmake -spec android-clang \
    -android-abis "$android_abi" \
    -android-platform "android-$android_api_level" \
    "$repository_root/geometrize.pro"
make -j"${BUILD_JOBS:-2}"
make install INSTALL_ROOT="$build_dir/android-build"

deployment_settings="$(find "$build_dir" -maxdepth 2 -type f -name '*deployment-settings.json' -print -quit)"
if [[ -z "$deployment_settings" ]]; then
    echo "Qt did not generate Android deployment settings." >&2
    exit 1
fi

"$androiddeployqt" \
    --input "$deployment_settings" \
    --output "$build_dir/android-build" \
    --android-platform "android-$android_api_level" \
    --jdk "$JAVA_HOME" \
    --gradle
