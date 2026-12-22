#!/usr/bin/env bash
# A dependency-free Android build using the official SDK Build Tools and JDK.
# Run from any directory. All outputs and generated test keys remain under build/.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$HERE"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
if [[ -z "$SDK" ]]; then echo "Set ANDROID_SDK_ROOT to Android SDK (platform 35, Build Tools 35.0.0)." >&2; exit 2; fi
BT="${ANDROID_BUILD_TOOLS:-$SDK/build-tools/35.0.0}"
PLATFORM="${ANDROID_PLATFORM_JAR:-$SDK/platforms/android-35/android.jar}"
ASSETS="${TODAYARCHIVE_ASSET_ROOT:-$HERE/../entry/src/main/resources/rawfile}"
ICON="${TODAYARCHIVE_APP_ICON:-$HERE/../AppScope/resources/base/media/app_icon.png}"
for f in "$BT/aapt2" "$BT/d8" "$BT/zipalign" "$BT/apksigner" "$PLATFORM" "$ASSETS/archives-noon.webp" "$ICON"; do
 [[ -e "$f" ]] || { echo "Missing required input: $f" >&2; exit 2; }
done
mkdir -p build
STAGE="$(mktemp -d "$HERE/build/stage-XXXXXX")"
trap 'rm -rf -- "$STAGE"' EXIT
mkdir -p "$STAGE/assets/assets" "$STAGE/res/drawable" "$STAGE/classes" "$STAGE/dex"
cp -a app/src/main/assets/. "$STAGE/assets/"
cp -a "$ASSETS/." "$STAGE/assets/assets/"
cp "$ICON" "$STAGE/assets/assets/app_icon.png"
cp -a app/src/main/res/. "$STAGE/res/"
cp "$ICON" "$STAGE/res/drawable/app_icon.png"
"$BT/aapt2" compile --dir "$STAGE/res" -o "$STAGE/res.zip"
"$BT/aapt2" link -o "$STAGE/base.apk" -I "$PLATFORM" --manifest app/src/main/AndroidManifest.xml -A "$STAGE/assets" "$STAGE/res.zip"
JAVA_SOURCES=()
while IFS= read -r -d '' src; do JAVA_SOURCES+=("$src"); done < <(find app/src/main/java -name '*.java' -print0)
if command -v javac >/dev/null 2>&1; then
 javac -encoding UTF-8 -source 8 -target 8 -bootclasspath "$PLATFORM" -classpath "$PLATFORM" -d "$STAGE/classes" "${JAVA_SOURCES[@]}"
elif [[ -n "${ECJ_JAR:-}" && -f "$ECJ_JAR" ]]; then
 java -jar "$ECJ_JAR" -encoding UTF-8 -source 1.8 -target 1.8 -bootclasspath "$PLATFORM" -classpath "$PLATFORM" -d "$STAGE/classes" "${JAVA_SOURCES[@]}"
else echo "A JDK with javac is required (or supply ECJ_JAR)." >&2; exit 2; fi
CLASS_FILES=()
while IFS= read -r -d '' src; do CLASS_FILES+=("$src"); done < <(find "$STAGE/classes" -name '*.class' -print0)
"$BT/d8" --min-api 24 --lib "$PLATFORM" --output "$STAGE/dex" "${CLASS_FILES[@]}"
(cd "$STAGE/dex"; zip -q -0 "$STAGE/base.apk" classes*.dex)
"$BT/zipalign" -f -p 4 "$STAGE/base.apk" "$STAGE/aligned.apk"
OUT="$HERE/build/TodayArchive-Android-1.0.1-beta-test.apk"
if [[ -n "${ARCHIVE_SIGNING_KEYSTORE:-}" ]]; then
 OUT="$HERE/build/TodayArchive-Android-1.0.1-beta.apk"
fi
if [[ "${ARCHIVE_REQUIRE_RELEASE_SIGNING:-0}" == 1 && -z "${ARCHIVE_SIGNING_KEYSTORE:-}" ]]; then
 echo "Public release requires stable owner signing." >&2; exit 2
fi
if [[ -n "${ARCHIVE_SIGNING_KEYSTORE:-}" ]]; then
 : "${ARCHIVE_SIGNING_ALIAS:?Set ARCHIVE_SIGNING_ALIAS}"
 : "${ARCHIVE_SIGNING_PASSWORD:?Set ARCHIVE_SIGNING_PASSWORD}"
 export ARCHIVE_SIGNING_KEY_PASSWORD="${ARCHIVE_SIGNING_KEY_PASSWORD:-$ARCHIVE_SIGNING_PASSWORD}"
 "$BT/apksigner" sign --ks "$ARCHIVE_SIGNING_KEYSTORE" --ks-key-alias "$ARCHIVE_SIGNING_ALIAS" --ks-pass env:ARCHIVE_SIGNING_PASSWORD --key-pass env:ARCHIVE_SIGNING_KEY_PASSWORD --out "$OUT" "$STAGE/aligned.apk"
else
 DEBUG_KEY="$HERE/build/local-test.keystore"
 if [[ ! -f "$DEBUG_KEY" ]]; then
  keytool -genkeypair -noprompt -keystore "$DEBUG_KEY" -storepass android -keypass android -alias todayarchive-test -keyalg RSA -keysize 2048 -validity 10000 -dname "CN=TodayArchive Test Build,O=Development,C=CN" >/dev/null 2>&1
 fi
 "$BT/apksigner" sign --ks "$DEBUG_KEY" --ks-key-alias todayarchive-test --ks-pass pass:android --key-pass pass:android --out "$OUT" "$STAGE/aligned.apk"
fi
CERT_OUTPUT=$("$BT/apksigner" verify --verbose --print-certs "$OUT")
printf "%s\n" "$CERT_OUTPUT"
if [[ -n "${ARCHIVE_EXPECTED_CERT_SHA256:-}" ]]; then
 actual=$(printf "%s\n" "$CERT_OUTPUT" | sed -n 's/^Signer #1 certificate SHA-256 digest: //p')
 [[ "$actual" == "$ARCHIVE_EXPECTED_CERT_SHA256" ]] || { echo "Signing certificate does not match the pinned release certificate." >&2; exit 3; }
fi
"$BT/zipalign" -c -p 4 "$OUT"
sha256sum "$OUT" | tee "$OUT.sha256"
echo "APK: $OUT"
