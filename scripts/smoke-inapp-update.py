"""Exercise the new updater against published v1.2.9 using an older signed CI fixture.
The fixture has ads disabled; the installed update is never opened online.
"""
import re
import http.client
from update_connect_proxy import start_proxy
from pathlib import Path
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

DIAGNOSTICS = Path("update-diagnostics")
DIAGNOSTICS.mkdir(exist_ok=True)
UI_PATH = "/data/local/tmp/wave-ui.xml"
last_labels = None

def nodes():
    global last_labels
    try:
        adb("shell", "rm", "-f", UI_PATH)
        output = adb("shell", "uiautomator", "dump", UI_PATH, timeout=20)
        xml = adb("shell", "cat", UI_PATH)
        parsed = list(ET.fromstring(xml).iter("node"))
        (DIAGNOSTICS / "last-ui.xml").write_text(xml, encoding="utf-8")
        labels = sorted({value.strip() for node in parsed for value in (node.get("text", ""), node.get("content-desc", "")) if value.strip()})
        if labels != last_labels:
            print("Visible UI labels:", labels, flush=True)
            last_labels = labels
        return parsed
    except (subprocess.SubprocessError, ET.ParseError) as error:
        print("UI dump failed:", str(error), getattr(error, "output", ""), flush=True)
        return []

def capture_diagnostics():
    subprocess.run(["adb", "exec-out", "screencap", "-p"], stdout=(DIAGNOSTICS / "screen.png").open("wb"), check=False, timeout=20)
    (DIAGNOSTICS / "activity.txt").write_text(adb("shell", "dumpsys", "activity", "activities", check=False), encoding="utf-8")
    (DIAGNOSTICS / "logcat.txt").write_text(adb("logcat", "-d", "-v", "brief", check=False), encoding="utf-8")

def tap_label(labels, seconds=100):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        for node in nodes():
            values = [node.get("text", ""), node.get("content-desc", "")]
            if any(part.strip() in labels for value in values for part in value.splitlines()) and node.get("enabled", "true") != "false":
                bounds = list(map(int, re.findall(r"\d+", node.get("bounds", ""))))
                if len(bounds) == 4 and bounds[2] > bounds[0] and bounds[3] > bounds[1]:
                    adb("shell", "input", "tap", str((bounds[0]+bounds[2])//2), str((bounds[1]+bounds[3])//2))
                    print("Tapped", values, flush=True)
                    return
            if any("Update failed" in value for value in values):
                raise RuntimeError("The in-app updater displayed an error")
        time.sleep(1)
    raise RuntimeError("UI button not found: " + repr(labels))

proxy = start_proxy()
try:
    # First prove the runner can tunnel to the public GitHub API using real TLS.
    connection = http.client.HTTPSConnection("127.0.0.1", 18765, timeout=30)
    connection.set_tunnel("api.github.com", 443)
    try:
        connection.request("GET", "/repos/tdavor/WaveDrive/releases?per_page=30", headers={"User-Agent": "WaveDrive-CI", "Accept": "application/vnd.github+json"})
        response = connection.getresponse()
        assert response.status == 200, f"Runner GitHub API preflight HTTP {response.status}"
        response.read()
        print("Runner HTTPS tunnel preflight succeeded", flush=True)
    finally:
        connection.close()
    print(adb("reverse", "tcp:18765", "tcp:18765"), flush=True)
    adb("shell", "svc", "wifi", "enable")
    adb("shell", "svc", "data", "enable")
    adb("shell", "input", "keyevent", "82")
    print(adb("install", "fixture/update-fixture.apk", timeout=90), flush=True)
    assert version() and version().group(1) == "1.2.8"
    # Pregrant only the install-source setting to focus this regression test
    # on the in-app download, verified APK and PackageInstaller callback.
    adb("shell", "appops", "set", PKG, "REQUEST_INSTALL_PACKAGES", "allow")
    adb("logcat", "-c")
    print(adb("shell", "am", "start", "-W", "-n", PKG + "/.MainActivity"), flush=True)
    # CI fixture bypasses unrelated startup dialogs, but displays the same
    # actual update approval dialog as the production app.
    tap_label({"Update now"}, seconds=150)
    # Android installer is reached only after the actual GitHub download,
    # checksum, package, version and signing-certificate verification.
    tap_label({"Update", "Install"}, seconds=360)
    # Do not open the production ad-enabled application on the network.
    adb("shell", "svc", "wifi", "disable")
    adb("shell", "svc", "data", "disable")
    deadline = time.monotonic() + 90
    while time.monotonic() < deadline:
        current = version()
        if current and current.group(1) == "1.2.9":
            print("In-app update from fixture 1.2.8 to published 1.2.9 succeeded", flush=True)
            break
        time.sleep(2)
    else:
        raise RuntimeError("Android did not install the verified APK")
finally:
    proxy.shutdown()
    proxy.server_close()
    adb("reverse", "--remove", "tcp:18765", check=False)
    try:
        capture_diagnostics()
    except Exception as error:
        print("Diagnostics capture failed:", error, flush=True)
    print(adb("shell", "dumpsys", "package", PKG, check=False)[-10000:], flush=True)
    log = adb("logcat", "-d", "-v", "brief", check=False)
    print("\n".join(line for line in log.splitlines() if any(s in line for s in ["WaveDriveUpdate", "WaveDrive update", "AndroidRuntime", "PackageInstaller", "E/flutter"]))[-16000:], flush=True)
