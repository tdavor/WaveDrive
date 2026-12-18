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
# Pretty instrumentation output hides the final protocol result code.
# Use raw output so both the probe's marker and Android's result are verified.
probe_exit=0
adb shell am instrument -w -r "$probe/.CarProbe" | tee car-browser-test.txt || probe_exit=$?
# Preserve diagnostic evidence even when the probe or its assertions fail.
adb shell dumpsys activity activities > car-activities.txt
adb logcat -d -b crash > car-crash.txt
if [[ "$probe_exit" -ne 0 ]] || ! grep -Fq 'WAVEDRIVE_CAR_PROBE_PASS:' car-browser-test.txt || ! grep -Eq '^INSTRUMENTATION_CODE: -1[[:space:]]*$' car-browser-test.txt; then
  echo '::error::Independent media browser probe did not return PASS and Android RESULT_OK'
  exit 1
fi
if grep -E 'mResumedActivity|topResumedActivity' car-activities.txt | grep -F "$pkg"; then
  echo '::error::Media browsing unexpectedly opened the phone Activity'
  exit 1
fi
if grep -F "$pkg" car-crash.txt; then exit 1; fi
echo 'Independent media browser probe passed; no phone Activity or WaveDrive crash detected'
adb shell am force-stop "$pkg"
