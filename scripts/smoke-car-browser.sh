#!/usr/bin/env bash
set -euo pipefail
pkg=com.wavedrive.wavedrive
probe=com.wavedrive.carprobe
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
tools="$(find "$ANDROID_HOME/build-tools" -type f -name aapt | sort -V | tail -1 | xargs dirname)"
platform="$ANDROID_HOME/platforms/android-35/android.jar"
test -f "$platform"
mkdir -p "$work/classes" "$work/dex"
javac --release 8 -classpath "$platform" -d "$work/classes" scripts/car-browser-probe/CarProbe.java
"$tools/d8" --lib "$platform" --min-api 23 --output "$work/dex" $(find "$work/classes" -name '*.class')
"$tools/aapt" package -f -M scripts/car-browser-probe/AndroidManifest.xml -I "$platform" -F "$work/unsigned.apk"
(cd "$work/dex" && "$tools/aapt" add "$work/unsigned.apk" classes.dex)
"$tools/zipalign" -f 4 "$work/unsigned.apk" "$work/aligned.apk"
keytool -genkeypair -keystore "$work/probe.jks" -storepass android -keypass android -alias probe -keyalg RSA -keysize 2048 -validity 10 -dname CN=CI >/dev/null 2>&1
"$tools/apksigner" sign --ks "$work/probe.jks" --ks-pass pass:android --key-pass pass:android --out "$work/probe.apk" "$work/aligned.apk"

adb install -r candidate/app-x86_64-release.apk
adb install -r "$work/probe.apk"
adb shell am force-stop "$pkg"
adb logcat -c
adb shell am instrument -w "$probe/.CarProbe" | tee car-browser-test.txt
grep -F 'WAVEDRIVE_CAR_PROBE_PASS' car-browser-test.txt
grep -F 'INSTRUMENTATION_CODE: -1' car-browser-test.txt
adb shell dumpsys activity activities > car-activities.txt
if grep -E 'mResumedActivity|topResumedActivity' car-activities.txt | grep -F "$pkg"; then
  echo '::error::Media browsing unexpectedly opened the phone Activity'
  exit 1
fi
adb logcat -d -b crash > car-crash.txt
if grep -F "$pkg" car-crash.txt; then exit 1; fi
adb shell am force-stop "$pkg"
