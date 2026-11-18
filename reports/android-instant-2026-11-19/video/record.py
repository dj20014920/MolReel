# Records the Play accessibility-declaration video on the connected Galaxy and writes marks.json
# (seconds from recording start for each step) for captions. Start state: service off, no consent, app in English.
import json, re, subprocess, time, os

ADB = os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")
OUT = os.path.dirname(os.path.abspath(__file__))
marks = []


def sh(cmd):
    return subprocess.run([ADB, "shell", cmd], capture_output=True, text=True).stdout


def tap(x, y, wait):
    sh(f"input tap {x} {y}")
    time.sleep(wait)


def find(pattern):
    sh("uiautomator dump /sdcard/ui.xml >/dev/null 2>&1")
    xml = sh("cat /sdcard/ui.xml")
    out = []
    for m in re.finditer(r'<node [^>]*?text="([^"]*)"[^>]*?content-desc="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
        t, d, a, b, c, e = m.groups()
        if re.search(pattern, t):
            out.append(((int(a) + int(c)) // 2, (int(b) + int(e)) // 2))
    return out


def mark(name):
    marks.append((name, round(time.time() - t0, 2)))
    print(name, marks[-1][1], flush=True)


sh("rm -f /sdcard/molreel_a11y.mp4; input keyevent HOME")
time.sleep(1.5)
rec = subprocess.Popen([ADB, "shell", "screenrecord --bit-rate 8000000 --time-limit 180 /sdcard/molreel_a11y.mp4"])
t0 = time.time()
time.sleep(2.0)

mark("open_app")
sh("input swipe 540 1900 540 700 250"); time.sleep(1.2)
sh("input swipe 900 1300 150 1300 250"); time.sleep(1.2)
icons = sorted(find(r"^MolReel$"))
tap(*icons[-1], 3.0)  # the store build (the other icon is an old QA build)

mark("home_card"); time.sleep(3.0)
tap(540, 668, 1.5)
mark("disclosure"); time.sleep(8.0)

mark("decline"); tap(539, 2094, 3.0)
mark("retrigger"); tap(540, 668, 4.0)

mark("agree"); tap(539, 1878, 3.0)
mark("settings"); tap(220, 1822, 2.0)
row = find(r"^MolReel$")
tap(*row[0], 2.5)
mark("toggle"); tap(939, 420, 2.5)
mark("allow"); tap(864, 2328, 3.0)

mark("back_to_app")
sh("monkey -p app.reeldim -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1"); time.sleep(4.0)

# Instagram blocks screen recording (FLAG_SECURE: black frames), so the demo uses Chrome, also a chosen app here.
mark("home")
sh("input keyevent HOME"); time.sleep(2.5)
mark("chrome_tap")
tap(410, 2343, 6.0)  # Chrome in the home-screen dock
mark("leave"); sh("input keyevent HOME"); time.sleep(4.0)
mark("end")

sh("pkill -INT screenrecord")
rec.wait(timeout=20)
time.sleep(1.5)
subprocess.run([ADB, "pull", "/sdcard/molreel_a11y.mp4", os.path.join(OUT, "raw.mp4")], check=True)
json.dump(marks, open(os.path.join(OUT, "marks.json"), "w"), indent=1)
