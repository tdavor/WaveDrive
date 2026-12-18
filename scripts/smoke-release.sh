#!/usr/bin/env bash
set -euo pipefail
pkg=com.wavedrive.wavedrive
# Avoid real ad impressions and external network dependencies on CI.
adb shell svc wifi disable
adb shell svc data disable
adb shell input keyevent 82
adb shell getprop ro.product.cpu.abilist
install_launch() {
  local name="$1" file="$2" version="$3"
  echo "::group::$name"
  adb logcat -c
  adb install -r "$file"
  adb shell dumpsys package "$pkg" > package.txt
  grep -F "versionName=$version" package.txt
  # Verify the exported media browse service resolves before opening the phone UI.
  adb shell cmd package query-services --brief -a android.media.browse.MediaBrowserService -p "$pkg" | grep -F 'com.ryanheise.audioservice.AudioService'
  adb shell am force-stop "$pkg"
  adb logcat -c
  adb shell am start -W -n "$pkg/.MainActivity" | tee launch.txt
  grep -F 'Status: ok' launch.txt
  sleep 20
  adb shell pidof "$pkg"
  adb shell dumpsys activity activities > activities.txt
  grep -E 'mResumedActivity|topResumedActivity' activities.txt | grep -F "$pkg"
  adb logcat -d -b crash > crash.txt
  cat crash.txt
  if grep -F "$pkg" crash.txt; then
    echo "::error::$name crashed"
    return 1
  fi
  adb logcat -d -v brief > runtime.txt
  if grep -E 'E/flutter.*Unhandled Exception|E/flutter.*FATAL EXCEPTION' runtime.txt; then
    echo "::error::$name reported an unhandled Flutter error"
    return 1
  fi
  adb shell am force-stop "$pkg"
  echo "::endgroup::"
}
install_launch 'Fresh previous version' old/WaveDrive-v1.2.11-x86_64.apk 1.2.11
install_launch 'Upgrade to rebuilt 1.2.12' candidate/app-x86_64-release.apk 1.2.12
adb uninstall "$pkg"
install_launch 'Fresh rebuilt 1.2.12' candidate/app-x86_64-release.apk 1.2.12
