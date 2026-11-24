#!/usr/bin/env python3
"""Capture MolReel 1.1.0 (debug build) on the emulator resized to a 10" tablet: disclosure, picker, home. usage: tab_capture.py ko|en"""
import re, subprocess, sys, time
import xml.etree.ElementTree as ET
from pathlib import Path

ADB = [str(Path.home() / "Library/Android/sdk/platform-tools/adb"), "-s", "emulator-5554"]
OUT = Path("/Users/dj/Desktop/몰릴/release/store-1.1.0-android/poster/raw-tablet")
PKG = "app.reeldim"

def sh(*a, **k):
    return subprocess.run(ADB + list(a), capture_output=True, text=True, **k).stdout

def shot(name):
    data = subprocess.run(ADB + ["exec-out", "screencap", "-p"], capture_output=True).stdout
    (OUT / f"{name}.png").write_bytes(data)

def nodes():
    sh("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    xml = sh("exec-out", "cat", "/sdcard/ui.xml")
    out = []
    for n in ET.fromstring(xml).iter("node"):
        m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", n.get("bounds", ""))
        if m:
            x0, y0, x1, y1 = map(int, m.groups())
            out.append(dict(text=n.get("text", ""), cls=n.get("class", ""), clickable=n.get("clickable") == "true",
                            cx=(x0 + x1) // 2, cy=(y0 + y1) // 2, b=(x0, y0, x1, y1)))
    return out

def find(pattern, cls=None, tries=10):
    for _ in range(tries):
        for n in nodes():
            if re.fullmatch(pattern, n["text"]) and (cls is None or n["cls"].endswith(cls)):
                return n
        time.sleep(1.5)
    raise SystemExit(f"not found: {pattern}")

def tap_xy(x, y):
    sh("shell", "input", "tap", str(x), str(y))

def tap(pattern, cls=None):
    n = find(pattern, cls)
    tap_xy(n["cx"], n["cy"])

lang = sys.argv[1]
loc = {"ko": "ko-KR", "en": "en-US"}[lang]
sh("shell", "am", "force-stop", PKG)
sh("shell", "pm", "clear", PKG)
sh("shell", "cmd", "locale", "set-app-locales", PKG, "--locales", loc)
sh("shell", "am", "start", "-n", f"{PKG}/.ui.MainActivity")
time.sleep(6)

# 1 setup card -> disclosure
find(r"MolReel")
tap_xy(800, 392)
time.sleep(3)
shot(f"{lang}-disclosure")
# 2 agree, then turn the service on the way a user would in Settings
agree = [n for n in nodes() if n["clickable"] is False and re.fullmatch(r"동의|Agree", n["text"])]
tap_xy(agree[0]["cx"], agree[0]["cy"])
time.sleep(3)
sh("shell", "settings", "put", "secure", "enabled_accessibility_services", f"{PKG}/{PKG}.DimService")
sh("shell", "settings", "put", "secure", "accessibility_enabled", "1")
time.sleep(2)
sh("shell", "input", "keyevent", "KEYCODE_BACK")   # leave Settings, back to MolReel
time.sleep(3)
if PKG not in sh("shell", "dumpsys", "activity", "activities"):
    raise SystemExit("MolReel is not on screen")
top = [l for l in sh("shell", "dumpsys", "activity", "activities").splitlines() if "topResumedActivity" in l]
if not top or PKG + "/" not in top[0]:
    sh("shell", "input", "keyevent", "KEYCODE_BACK")
    time.sleep(3)

# 3 picker
tap(r"앱 추가|Add apps")
time.sleep(3)
shot(f"{lang}-picker")
# 4 choose Chrome and YouTube by scrolling the list (typing is garbled by the Korean keyboard)
for name in ("Chrome", "YouTube"):
    for _ in range(14):
        row = [n for n in nodes() if n["text"] == name and not n["cls"].endswith("EditText")]
        if row:
            tap_xy(row[0]["cx"], row[0]["cy"])
            break
        sh("shell", "input", "swipe", "800", "1150", "800", "950", "350")
        time.sleep(0.6)
    else:
        raise SystemExit(f"{name} not in list")
    time.sleep(1)
tap(r"추가|Add")
time.sleep(3)
shot(f"{lang}-home")
print("captured", lang)
