# Adds an English caption band under raw.mp4 and a labelled simulated-darkening while the chosen app is open.
# Times come from the 1-second timeline of raw.mp4 (timeline.png), not from host clocks.
import os, subprocess
from PIL import Image, ImageDraw, ImageFont

D = os.path.dirname(os.path.abspath(__file__))
W, BAND = 1080, 420
FONT = "/System/Library/Fonts/HelveticaNeue.ttc"
big = ImageFont.truetype(FONT, 46, index=1)   # bold
small = ImageFont.truetype(FONT, 34, index=0)

DIM_FROM, DIM_TO = 56.3, 62.0  # Chrome on screen (dimming starts ~0.3 s after launch, per DisplayPowerController log)
CAPS = [
    (0.0, 8.0, "1. Opening MolReel on the device", None),
    (8.0, 14.0, "MolReel needs one permission: Accessibility. The user taps “Turn on”.", None),
    (14.0, 24.0, "2. In-app disclosure, shown before any access:", "what MolReel sees, why it needs it, and how the data is used."),
    (24.0, 27.0, "3. “Don't agree”: nothing is accessed. Back in the app.", None),
    (27.0, 31.0, "4. Tapping “Turn on” again shows the disclosure again.", None),
    (31.0, 48.5, "5. “Agree” opens Accessibility settings:", "Installed apps › MolReel › On › Allow."),
    (48.5, 53.0, "6. Setup done. Chosen apps: Instagram, Chrome.", "Brightness when an app opens: 15%."),
    (53.0, DIM_FROM, "7. Core feature: open a chosen app.", "Chrome is used here because Instagram blocks screen recording."),
    (DIM_FROM, DIM_TO, "MolReel lowers the screen brightness to 15% (~0.3 s).",
     "Darkening is simulated: screen recordings don't capture display brightness."),
    (DIM_TO, 66.2, "8. Leaving the app restores the user's own brightness.", None),
]


def wrap(text, font, width):
    words, lines, line = text.split(), [], ""
    for w in words:
        t = (line + " " + w).strip()
        if font.getlength(t) <= width:
            line = t
        else:
            lines.append(line)
            line = w
    return lines + [line]


paths = []
for i, (a, b, main, sub) in enumerate(CAPS):
    img = Image.new("RGB", (W, BAND), (16, 16, 18))
    d = ImageDraw.Draw(img)
    y = 60
    for line in wrap(main, big, W - 120):
        d.text((60, y), line, font=big, fill=(255, 255, 255))
        y += 62
    if sub:
        y += 14
        for line in wrap(sub, small, W - 120):
            d.text((60, y), line, font=small, fill=(200, 200, 205))
            y += 46
    p = os.path.join(D, f"cap{i}.png")
    img.save(p)
    paths.append(p)

inputs = ["-i", os.path.join(D, "raw.mp4")]
for p in paths:
    inputs += ["-loop", "1", "-i", p]
chain = (f"[0:v]fps=30,tpad=stop_mode=clone:stop_duration=3.6,pad={W}:2636+{BAND}:0:0:black,"
         f"drawbox=x=0:y=0:w={W}:h=2636:color=black@0.6:t=fill:enable='between(t,{DIM_FROM},{DIM_TO})'[v0]")
last = "v0"
for i, (a, b, _, _) in enumerate(CAPS):
    chain += f";[{last}][{i + 1}:v]overlay=0:2636:shortest=1:enable='between(t,{a},{b})'[v{i + 1}]"
    last = f"v{i + 1}"
out = os.path.join(D, "molreel_accessibility_disclosure.mp4")
subprocess.run(["ffmpeg", "-v", "error", "-y", *inputs, "-filter_complex", chain, "-map", f"[{last}]",
                "-t", "66.2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", out], check=True)
print(out)
