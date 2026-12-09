#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")/.."

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}
: "${sdk:?set ANDROID_HOME to run Android build tests}"
export ANDROID_HOME="$(cd -- "$sdk" && pwd)"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cp -R build.sh android "$tmp/"
cd -- "$tmp"
mkdir fixture
printf '%s\n' 'package fixture; public class Library {}' > fixture/Library.java
javac --release 8 -Xlint:-options -d fixture fixture/Library.java
printf '%s\n' 'required payload' > fixture/fixture-resource.properties
jar --create --file android/vendor/fixture.jar -C fixture fixture -C fixture fixture-resource.properties
(cd android/vendor && { printf '\n'; sha256sum fixture.jar; } >> dependencies.sha256)

apk=$(./build.sh android)
jar --list --file "$apk" > fixture/entries
grep -Fxq 'fixture-resource.properties' fixture/entries
grep -Fxq 'resources.arsc' fixture/entries
grep -Fxq 'classes.dex' fixture/entries
(cd fixture && jar --extract --file "$apk" classes.dex)
"$ANDROID_HOME/build-tools/36.0.0/dexdump" fixture/classes.dex > fixture/dexdump
grep -Fq 'Lfixture/Library;' fixture/dexdump
sha256sum "$apk" > fixture/apk.sha256

printf '%s' 'tampered' >> android/vendor/fixture.jar
if ./build.sh android > fixture/stdout 2> fixture/stderr; then
    echo 'Build accepted a tampered JAR' >&2
    exit 1
fi
test ! -s fixture/stdout
grep -Fq 'fixture.jar: FAILED' fixture/stderr
sha256sum --check fixture/apk.sha256
echo 'Android build regression tests passed.'