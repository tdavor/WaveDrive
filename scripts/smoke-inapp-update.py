"""Exercise the new updater against published v1.2.8 using an older signed CI fixture.
The fixture has ads disabled; the installed update is never opened online.
"""
import re
import subprocess
import time
import xml.etree.ElementTree as ET

PKG = "com.wavedrive.wavedrive"

def adb(*args, timeout=30, check=True):
    return subprocess.run(
        ["adb", *args], text=True, stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT, timeout=timeout, check=check
    ).stdout

def version():
    return re.search(r"versionName=([^\s]+)", adb("shell", "dumpsys", "package", PKG))

def nodes():
    try:
        adb("shell", "rm", "-f", "/sdcard/wave-ui.xml")
        adb("shell", "uiautomator", "dump", "/sdcard/wave-ui.xml", timeout=15)
        return list(ET.fromstring(adb("shell", "cat", "/sdcard/wave-ui.xml")).iter("node"))
    except (subprocess.SubprocessError, ET.ParseError):
        return []

def tap_label(labels, seconds=100):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        for node in nodes():
            values = [node.get("text", ""), node.get("content-desc", "")]
            if any(value.strip() in labels for value in values) and node.get("enabled") == "true":
                bounds = list(map(int, re.findall(r"\d+", node.get("bounds", ""))))
                if len(bounds) == 4 and bounds[2] > bounds[0] and bounds[3] > bounds[1]:
                    adb("shell", "input", "tap", str((bounds[0]+bounds[2])//2), str((bounds[1]+bounds[3])//2))
                    print("Tapped", values, flush=True)
                    return
            if any("Update failed" in value for value in values):
                raise RuntimeError("The in-app updater displayed an error")
        time.sleep(1)
    raise RuntimeError("UI button not found: " + repr(labels))

try:
    adb("shell", "svc", "wifi", "enable")
    adb("shell", "svc", "data", "enable")
    adb("shell", "input", "keyevent", "82")
    print(adb("install", "fixture/update-fixture.apk", timeout=90), flush=True)
    assert version() and version().group(1) == "1.2.7"
    # Pregrant only the install-source setting to focus this regression test
    # on the in-app download, verified APK and PackageInstaller callback.
    adb("shell", "appops", "set", PKG, "REQUEST_INSTALL_PACKAGES", "allow")
    adb("logcat", "-c")
    print(adb("shell", "am", "start", "-W", "-n", PKG + "/.MainActivity"), flush=True)
    tap_label({"OK"})
    tap_label({"Update now"})
    # Android installer is reached only after the actual GitHub download,
    # checksum, package, version and signing-certificate verification.
    tap_label({"Update", "Install"}, seconds=360)
    # Do not open the production ad-enabled application on the network.
    adb("shell", "svc", "wifi", "disable")
    adb("shell", "svc", "data", "disable")
    deadline = time.monotonic() + 90
    while time.monotonic() < deadline:
        current = version()
        if current and current.group(1) == "1.2.8":
            print("In-app update from fixture 1.2.7 to published 1.2.8 succeeded", flush=True)
            break
        time.sleep(2)
    else:
        raise RuntimeError("Android did not install the verified APK")
finally:
    print(adb("shell", "dumpsys", "package", PKG, check=False)[-10000:], flush=True)
    log = adb("logcat", "-d", "-v", "brief", check=False)
    print("\n".join(line for line in log.splitlines() if any(s in line for s in ["WaveDriveUpdate", "WaveDrive update", "AndroidRuntime", "PackageInstaller", "E/flutter"]))[-16000:], flush=True)
