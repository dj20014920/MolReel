#!/usr/bin/env python3
"""Translate the two Korean home-guide pictures into 16 languages with ChatGPT through `aside repl`.

Reuses the runner from the first-run guide (reports/qa-2026-11-19/ios/first-run/i18n_run.py) with these masters.
Usage: translate.py <chatgpt_tab_id> [...]      then: translate.py --install
Work files: reports/pro-ios-2026-11-27/home-guide/{masters,i18n}
"""
import importlib.util, json, pathlib, sys
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
WORK = ROOT / "reports/pro-ios-2026-11-27/home-guide"
ASSETS = ROOT / "ios/App/ReelDim/Assets.xcassets"
NAMES = ["homePlace", "homeSwitch"]

TOP = ('the grey bar "이 자동화를 활성화하려면 “위치”을(를) 구성하십시오." = To enable this automation, configure “Location”.; '
       'the sentence "내가 [위치] 에서 떠날 때" = "When I leave [Location]", where "위치" = Location stays inside its light-blue chip '
       '(blue text) and the rest is bold black, in the word order of the target language')
MASTERS = {
    "homePlace": [TOP + '; keep the orange outline around the chip, resized to fit the translated chip'],
    "homeSwitch": [TOP + '; keep the orange circle around the blue arrow button',
                   'the two rows below: "시간 범위" = Time Range, "자동화" = Automation (keep both switches and the orange box)'],
}


def prompt(master, lang):
    w, h = Image.open(WORK / f"masters/{master}_ko.png").size
    language = LANGUAGES[lang]
    items = "\n".join(f"- {s}" for s in MASTERS[master])
    return (f"Edit the attached iPhone screenshot (the Shortcuts app). Change ONLY the text: translate it from Korean into {language}, "
            f"exactly the way Apple's iOS 27 Shortcuts app words these labels in {language}. Keep everything else pixel-identical: "
            f"background, the dashed outline, the walking-person icon, the blue arrow button, the grey x button, switches, the orange "
            f"highlight outlines, and the image size and aspect ratio (do not crop, pad or resize; the output must be {w}x{h} pixels). "
            f"Text to translate:\n{items}\n"
            f"Use the iOS system font for the script, the same sizes and weights as the original. If the sentence is too long for one "
            f"line, wrap it the way iOS would and keep it inside the dashed outline. Do not leave any Korean and do not invent other "
            f"text. Reply with the edited image only.")


LANGUAGES = {"en": "English", "ja": "Japanese", "zh-Hans": "Simplified Chinese", "zh-Hant": "Traditional Chinese (Taiwan)",
             "es": "Spanish", "pt-BR": "Brazilian Portuguese", "fr": "French", "de": "German", "it": "Italian", "ru": "Russian",
             "id": "Indonesian", "hi": "Hindi", "ar": "Arabic", "vi": "Vietnamese", "th": "Thai", "tr": "Turkish"}


def masters():
    for name in NAMES:
        image = Image.open(ASSETS / f"{name}_ko.imageset/{name}_ko.jpg").convert("RGB")
        if image.width > 3 * image.height:
            # The image model draws nothing wider than 3:1, so the wide picture is padded to that shape first.
            padded = Image.new("RGB", (image.width, image.width // 3), (242, 242, 247))
            padded.paste(image, (0, (padded.height - image.height) // 2))
            image = padded
        image.save(WORK / f"masters/{name}_ko.png")


def trimmed(image):
    """Cut the white bands the image model adds above and below, then bring the picture to 900 px wide."""
    grey = image.convert("L")
    rows = [y for y in range(grey.height) if min(grey.crop((0, y, grey.width, y + 1)).getdata()) < 248]
    top = next((y for y in rows if sum(grey.crop((0, y, grey.width, y + 1)).getdata()) / grey.width < 249), 0)
    bottom = next((y for y in reversed(rows) if sum(grey.crop((0, y, grey.width, y + 1)).getdata()) / grey.width < 249), grey.height - 1)
    image = image.crop((0, top, image.width, bottom + 1))
    return image.resize((900, round(image.height * 900 / image.width)), Image.LANCZOS)


def install():
    n = 0
    for src in sorted((WORK / "i18n").glob("*.png")):
        folder = ASSETS / f"{src.stem}.imageset"
        folder.mkdir(exist_ok=True)
        trimmed(Image.open(src).convert("RGB")).save(folder / f"{src.stem}.jpg", quality=90)
        (folder / "Contents.json").write_text(json.dumps(
            {"images": [{"filename": f"{src.stem}.jpg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}},
            indent=2) + "\n")
        n += 1
    print("installed", n)


def main():
    if "--install" in sys.argv:
        return install()
    masters()
    spec = importlib.util.spec_from_file_location("i18n_run", ROOT / "reports/qa-2026-11-19/ios/first-run/i18n_run.py")
    run = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(run)
    run.HERE, run.OUT, run.MASTERS, run.prompt = str(WORK), str(WORK / "i18n"), MASTERS, prompt
    # Regular chats on purpose: ChatGPT refuses to edit pictures in a temporary chat.
    # The old runner took the uploaded picture for the answer; only an image ChatGPT made counts.
    repl = run.repl
    run.repl = lambda js, timeout=118: repl(js.replace(
        "x.alt !== '사용자 첨부 파일' && x.naturalWidth >= 500",
        "/생성된 이미지|Generated image/i.test(x.alt) && x.naturalWidth >= 500 && !document.querySelector('[data-testid=stop-button]')"), timeout)
    run.main()


if __name__ == "__main__":
    main()
