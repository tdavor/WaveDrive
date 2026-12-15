#!/usr/bin/env bash
set -uo pipefail
pkg=com.wavedrive.wavedrive
result=0
# Avoid real ad impressions and external network dependencies during launch.
adb shell svc wifi disable || true
adb shell svc data disable || true
adb shell input keyevent 82 || true
adb shell getprop ro.product.cpu.abilist
install_launch() {
  local name="$1" file="$2"
  echo "::group::$name"
  adb logcat -c
  if ! adb install -r "$file"; then
    echo "::error::$name installation failed"
    adb logcat -d -t 350 | grep -Ei 'PackageInstaller|PackageManager|INSTALL_FAILED|NativeLibrary' || true
    result=1
    echo "::endgroup::"
    return
  fi
  adb shell dumpsys package "$pkg" | grep -E 'versionCode=|versionName=|primaryCpuAbi=|installerPackageName=' || true
  adb shell am force-stop "$pkg"
  adb logcat -c
  if ! adb shell am start -W -n "$pkg/.MainActivity"; then result=1; fi
  sleep 15
  adb shell pidof "$pkg" || { echo "::error::$name process not running"; result=1; }
  adb shell dumpsys activity activities | grep -E 'mResumedActivity|topResumedActivity' || true
  local log
  log="$(adb logcat -d -b crash)"
  printf '%s\n' "$log"
  if grep -F "$pkg" <<<"$log"; then echo "::error::$name crashed"; result=1; fi
  adb logcat -d -v brief | grep -E 'E/flutter|AndroidRuntime|WaveDriveCar|WaveDrive advertising|WaveDrive banner|FATAL EXCEPTION|MissingPluginException|UnsatisfiedLinkError' | tail -160 || true
  adb shell am force-stop "$pkg"
  echo "::endgroup::"
}
install_launch 'Fresh 1.2.7' old/WaveDrive-v1.2.7-x86_64.apk
install_launch 'Upgrade to 1.2.8' new/WaveDrive-v1.2.8-x86_64.apk
adb uninstall "$pkg" || true
install_launch 'Fresh 1.2.8' new/WaveDrive-v1.2.8-x86_64.apk
exit "$result"
