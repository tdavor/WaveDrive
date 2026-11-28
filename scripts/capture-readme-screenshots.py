#!/usr/bin/env python3
"""Capture actual WaveDrive release UI on a clean Android emulator."""
import re
import subprocess as sp
import time
import xml.etree.ElementTree as ET
from pathlib import Path

OUT=Path("docs/screenshots")
OUT.mkdir(parents=True,exist_ok=True)
captured=[]

def adb(*args,timeout=30):
    return sp.check_output(["adb",*args],timeout=timeout)

def nodes():
    try:
        adb("shell","uiautomator","dump","/sdcard/wavedrive-window.xml",timeout=15)
        root=ET.fromstring(adb("shell","cat","/sdcard/wavedrive-window.xml"))
        return list(root.iter("node"))
    except (sp.SubprocessError,ET.ParseError):
        return []

def labels(node):
    return [s.strip() for key in ("text","content-desc") for s in node.get(key,"").splitlines() if s.strip()]

def match(label,items):
    wanted=label.casefold()
    return next((n for n in items if any(s.casefold()==wanted or s.casefold().startswith(wanted+" •") for s in labels(n))),None)

def wait(label,seconds=40):
    until=time.monotonic()+seconds
    while time.monotonic()<until:
        node=match(label,nodes())
        if node is not None:
            return node
        time.sleep(1)
    return None

def click(node):
    coords=[int(v) for v in re.findall(r"\d+",node.get("bounds",""))]
    if len(coords)!=4:
        return False
    x1,y1,x2,y2=coords
    adb("shell","input","tap",str((x1+x2)//2),str((y1+y2)//2))
    time.sleep(1)
    return True

def tap(label,seconds=25):
    node=wait(label,seconds)
    return node is not None and click(node)

def capture(name,caption):
    time.sleep(1)
    data=adb("exec-out","screencap","-p")
    assert data.startswith(b"\x89PNG\r\n\x1a\n") and len(data)>10000
    (OUT/(name+".png")).write_bytes(data)
    captured.append((name,caption))
    print("Captured",name,flush=True)

def back():
    adb("shell","input","keyevent","KEYCODE_BACK")
    time.sleep(1)

adb("shell","am","start","-n","com.wavedrive.wavedrive/.MainActivity")
# On a fresh install this dialog appears automatically.
if wait("What's new",55) is not None:
    capture("whats-new","What's New – recent release history")
    if not tap("OK",15): back()
if wait("Background playback",25) is not None:
    if not tap("Later",10): back()

# Let the public radio directory load; don't include an empty/error screen.
if wait("Popular stations",30) is not None:
    time.sleep(12)
    items=nodes()
    bad=any(match(label,items) is not None for label in ("Directory unavailable","No stations found"))
    # Find visible station rows using their multiline accessibility labels.
    station_nodes=[]
    for n in items:
        if n.get("clickable")=="true" and len(labels(n))>=2:
            ls=labels(n)
            if any(s in ("Home","Favorites","Recent","All countries","Settings","Search radio stations...") for s in ls): continue
            if len(ls[0])>2:
                station_nodes.append(n)
    if not bad and station_nodes:
        capture("home","Discover and search radio stations")
        if click(station_nodes[0]) and wait("Now playing",20) is not None:
            time.sleep(5)
            capture("player","Full-screen radio player")
            back()

# Capture actual settings and radio alarm page even if the public directory is
# temporarily unavailable. No fake station data is injected into the app.
if tap("Settings",30) and wait("Radio alarm",20) is not None:
    capture("settings","Playback settings and extra features")
    if tap("Radio alarm",20):
        time.sleep(2)
        if wait("Radio alarm",10) is not None:
            capture("radio-alarm","Radio alarm configuration")
        back()
    # If the startup dialog wasn't accessible, open What's New from Settings.
    if not any(n=="whats-new" for n,_ in captured):
        for i in range(3):
            if tap("What's new",5):
                if wait("What's new",10) is not None:
                    capture("whats-new","What's New – recent release history")
                break
            adb("shell","input","swipe","500","1450","500","550","400")
            time.sleep(1)

assert len(captured)>=2, "Fewer than two verified screenshots; README not changed"
# Prefer the main screen and player before the feature screenshots.
order=["home","player","settings","radio-alarm","whats-new"]
captured.sort(key=lambda pair:order.index(pair[0]))
lines=["## Screenshots","","Actual screenshots of WaveDrive v1.1.2 on an Android emulator.",""]
for i in range(0,len(captured),3):
    group=captured[i:i+3]
    lines.append("<p>")
    for name,caption in group:
        lines.append('  <img src="docs/screenshots/'+name+'.png" alt="'+caption.replace('"','&quot;')+'" width="240" />')
    lines.extend(["</p>","", " · ".join(caption for _,caption in group),""])
Path("/tmp/wavedrive-screenshots-section.md").write_text("\n".join(lines)+"\n",encoding="utf-8")
print("Screenshots verified:",captured,flush=True)
