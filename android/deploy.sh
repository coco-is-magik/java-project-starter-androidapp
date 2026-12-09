#!/bin/bash
set -euo pipefail

if [[ $# != 1 || -z $1 ]]; then
    printf 'Usage: bash android/deploy.sh DEVICE_SERIAL\n' >&2
    exit 2
fi

cd -- "$(dirname -- "$0")/.."
apk=dist/android/app-debug.apk
if [[ ! -f $apk ]]; then
    printf 'No debug APK. Run ./build.sh android first.\n' >&2
    exit 1
fi

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
adb=adb
if [[ -n $sdk && -x $sdk/platform-tools/adb ]]; then
    adb="$sdk/platform-tools/adb"
fi

"$adb" -s "$1" install -r "$apk"
"$adb" -s "$1" shell am start -W -n cocoismagik.androidstarter/.MainActivity