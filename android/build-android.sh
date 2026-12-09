#!/bin/bash
set -euo pipefail

die() { printf 'Android build: %s\n' "$*" >&2; exit 1; }
[[ $# == 0 ]] || die 'usage: ./build.sh android'
cd -- "$(dirname -- "$0")/.."

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
[[ -n $sdk ]] || die 'set ANDROID_HOME to the SDK root'
platform="$sdk/platforms/android-36/android.jar"
tools="$sdk/build-tools/36.0.0"
[[ -f $platform ]] || die "missing $platform (install platforms;android-36)"
for tool in aapt2 d8 zipalign apksigner; do
    [[ -x $tools/$tool ]] || die "missing $tools/$tool (install build-tools;36.0.0)"
done

jars=()
checksums=()
declare -A locked=()
while read -r hash name extra || [[ -n $hash ]]; do
    [[ -z $hash || $hash == \#* ]] && continue
    [[ $hash =~ ^[a-f0-9]{64}$ && $name =~ ^[a-zA-Z0-9][a-zA-Z0-9._-]*\.jar$ && -z $extra ]] || die 'invalid vendor checksum entry'
    [[ ! ${locked[$name]+listed} ]] || die "duplicate vendor entry: $name"
    locked[$name]=1
    jars+=("android/vendor/$name")
    checksums+=("$hash  android/vendor/$name")
done < android/vendor/dependencies.sha256
shopt -s nullglob
for jar in android/vendor/*.jar; do
    [[ ${locked[${jar##*/}]+listed} ]] || die "unlocked vendor JAR: $jar"
done
if ((${#checksums[@]})); then
    printf '%s\n' "${checksums[@]}" | sha256sum --check --strict >&2
fi

mkdir -p dist/android
work=$(mktemp -d dist/android/.build.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/classes" "$work/dex" "$work/packer"

resources=()
if [[ -d android/res ]]; then
    "$tools/aapt2" compile --dir android/res -o "$work/res.zip" >&2
    resources+=("$work/res.zip")
fi
if [[ -d android/assets ]]; then
    resources+=(-A android/assets)
fi
mkdir "$work/generated"
"$tools/aapt2" link -I "$platform" --manifest android/AndroidManifest.xml \
    --java "$work/generated" -o "$work/resources.apk" "${resources[@]}" >&2

shopt -s globstar
sources=(android/src/**/*.java "$work"/generated/**/*.java)
classpath="$work/classes"
for jar in "${jars[@]}"; do classpath+=":$jar"; done
javac -source 8 -target 8 -Xlint:-options -bootclasspath "$platform" \
    -classpath "$classpath" -d "$work/classes" "${sources[@]}" >&2
classes=("$work"/classes/**/*.class)
"$tools/d8" --lib "$platform" --min-api 23 --output "$work/dex" \
    "${classes[@]}" "${jars[@]}" >&2

javac --release 17 -d "$work/packer" android/tools/PackApk.java >&2
java -cp "$work/packer" PackApk "$work/resources.apk" "$work/dex" \
    "$work/unsigned.apk" "${jars[@]}" >&2
"$tools/zipalign" -P 16 4 "$work/unsigned.apk" "$work/aligned.apk" >&2

keydir=${ANDROID_USER_HOME:-$HOME/.android}
keystore="$keydir/debug.keystore"
mkdir -p -- "$keydir"
if [[ ! -e $keystore ]]; then
    (umask 077; keytool -genkeypair -keystore "$keystore" -storetype JKS \
        -storepass android -keypass android -alias androiddebugkey \
        -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Android Debug,O=Android,C=US') >&2
fi
"$tools/apksigner" sign --ks "$keystore" --ks-key-alias androiddebugkey \
    --ks-pass pass:android --key-pass pass:android --v4-signing-enabled false \
    --out "$work/signed.apk" "$work/aligned.apk" >&2
"$tools/apksigner" verify "$work/signed.apk" >&2
"$tools/zipalign" -c -P 16 4 "$work/signed.apk" >&2
mv -f -- "$work/signed.apk" dist/android/app-debug.apk
printf '%s\n' "$PWD/dist/android/app-debug.apk"