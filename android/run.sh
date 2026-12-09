#!/bin/bash
set -euo pipefail

die() { printf 'Android runner: %s\n' "$*" >&2; exit 1; }
usage() { printf 'Usage: bash android/run.sh [--headless | --smoke]\n'; }
mode=interactive
case "$#:${1:-}" in
    0:) ;;
    1:--headless) mode=headless ;;
    1:--smoke) mode=smoke ;;
    1:-h|1:--help) usage; exit 0 ;;
    *) usage >&2; exit 2 ;;
esac
cd -- "$(dirname -- "$0")/.."

sdk_is_complete() {
    [[ -n $1 && -x $1/emulator/emulator && -x $1/platform-tools/adb &&
       -f $1/platforms/android-36/android.jar && -x $1/build-tools/36.0.0/aapt2 ]]
}
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
if ! sdk_is_complete "$sdk"; then
    sdk="$HOME/Android/Sdk"
    sdk_is_complete "$sdk" || die 'no complete Android SDK found; see the README for setup'
fi
sdk=$(cd -- "$sdk" && pwd -P)
export ANDROID_HOME="$sdk" ANDROID_SDK_ROOT="$sdk"
adb="$sdk/platform-tools/adb"
emulator="$sdk/emulator/emulator"
avd=starter-api36
port=5568
serial=emulator-$port
owned_pid=
log=

cleanup() {
    if [[ -n $owned_pid ]]; then
        kill "$owned_pid" 2>/dev/null || true
        wait "$owned_pid" 2>/dev/null || true
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

avd_name() {
    local reply
    reply=$(timeout 5s "$adb" -s "$1" emu avd name 2>/dev/null) || return
    reply=${reply%%$'\n'*}
    printf '%s\n' "${reply%$'\r'}"
}

devices=$(timeout 10s "$adb" devices) || die 'could not list adb devices'
reuse=false
port_in_use=false
while read -r device state _; do
    if [[ $device == "$serial" ]]; then port_in_use=true; fi
    if [[ $device =~ ^emulator-[0-9]+$ && $state == device && $(avd_name "$device") == "$avd" ]]; then
        serial=$device
        reuse=true
        break
    fi
done <<< "$devices"

if ! $reuse; then
    $port_in_use && die "$serial is occupied or still connecting; try again once it is ready"
    avds=$(timeout 10s "$emulator" -list-avds) || die 'could not list virtual devices'
    grep -Fxq "$avd" <<< "$avds" || die "AVD $avd is missing; see the README for setup"
fi

./build.sh android
if $reuse; then
    printf 'Using %s (%s).\n' "$avd" "$serial"
else
    mkdir -p dist/android
    log="$PWD/dist/android/emulator.log"
    flags=()
    if [[ $mode != interactive || -z ${DISPLAY:-}${WAYLAND_DISPLAY:-} ]]; then
        flags+=(-no-window -no-audio -gpu swiftshader)
    fi
    if [[ $mode == smoke ]]; then flags+=(-no-snapshot -no-boot-anim); fi
    printf 'Starting %s (%s); log: %s\n' "$avd" "$serial" "$log"
    "$emulator" -avd "$avd" -port "$port" "${flags[@]}" > "$log" 2>&1 &
    owned_pid=$!
fi

deadline=$((SECONDS + 100))
while :; do
    if [[ -n $owned_pid ]] && ! kill -0 "$owned_pid" 2>/dev/null; then
        die "emulator exited before boot; see $log"
    fi
    boot=$(timeout 5s "$adb" -s "$serial" shell getprop sys.boot_completed 2>/dev/null) || boot=
    [[ ${boot%$'\r'} == 1 ]] && break
    (( SECONDS < deadline )) || die "timed out waiting for $serial${log:+; see $log}"
    sleep 2
done
[[ $(avd_name "$serial") == "$avd" ]] || die "$serial is not the expected AVD ($avd)"
timeout 45s bash android/deploy.sh "$serial"

if [[ $mode == smoke ]]; then
    timeout 5s "$adb" -s "$serial" shell pidof cocoismagik.androidstarter >/dev/null
    printf 'Smoke test passed on %s.\n' "$serial"
elif [[ -n $owned_pid ]]; then
    printf 'App launched. Close the emulator or press Ctrl+C to stop it.\n'
    wait "$owned_pid"
    owned_pid=
fi