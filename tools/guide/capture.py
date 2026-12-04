"""Capture web-page screenshots for the user guide.

Needs the portal mock running (python tools/portal_preview.py, port 8080) and
Google Chrome. Writes docs/guide/shots/web_*.png at phone width, trimmed to
the page content.

    python tools/guide/capture.py            all pages
    python tools/guide/capture.py live home  only these
Set PORTAL_URL if the mock runs elsewhere, CHROME if Chrome is not found.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "guide" / "shots"
BASE = os.environ.get("PORTAL_URL", "http://localhost:8080")

PAGES = {
    "home": "/",
    "wifi": "/wifi",
    "wifi_pick": "/wifi?type=aq:tampa&pick=1",
    "settings": "/settings",
    "settings_search": "/settings?type=hq:gatwick",
    "airports": "/airports",
    "airports_find": "/airports?type=ident:orlando",
    "live": "/live",
}


def find_chrome():
    """Google Chrome / Chromium: $CHROME, else the usual install locations."""
    for c in (os.environ.get("CHROME"),
              r"C:\Program Files\Google\Chrome\Application\chrome.exe",
              "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
              shutil.which("google-chrome"), shutil.which("chromium"), shutil.which("chromium-browser")):
        if c and Path(c).exists():
            return c
    raise SystemExit("Google Chrome not found - set CHROME=/path/to/chrome")


def trim(path: Path):
    """Crop the empty background below the content (keeps a small margin)."""
    im = Image.open(path).convert("RGB")
    w, h = im.size
    bg = im.getpixel((w // 2, h - 2))
    px = im.load()
    bottom = h
    for y in range(h - 1, 0, -1):
        if any(sum(abs(a - b) for a, b in zip(px[x, y], bg)) > 24 for x in range(0, w, 3)):
            bottom = min(h, y + 40)
            break
    im.crop((0, 0, w, bottom)).save(path, optimize=True)


def main():
    chrome = find_chrome()
    only = sys.argv[1:]
    unknown = [n for n in only if n not in PAGES]
    if unknown:
        raise SystemExit(f"unknown page(s) {unknown}; choose from {list(PAGES)}")
    OUT.mkdir(parents=True, exist_ok=True)
    prof = tempfile.mkdtemp(prefix="guidecap")
    for name, url in PAGES.items():
        if only and name not in only:
            continue
        out = OUT / f"web_{name}.png"
        subprocess.run([chrome, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                        "--force-device-scale-factor=2", "--window-size=500,2400",
                        "--virtual-time-budget=6000", f"--user-data-dir={prof}",
                        f"--screenshot={out}", BASE + url],
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)
        trim(out)
        print(name, Image.open(out).size)


if __name__ == "__main__":
    main()
