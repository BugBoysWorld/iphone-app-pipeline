#!/usr/bin/env python3
"""Generate an image with the Draw Things HTTP API and save it as a PNG.

Lives at ~/Apps/_templates/tools/gen-image.py on Tim's Mac.
Requires Draw Things to be open, with its API Server turned on (default port 7860)
and a model loaded. Draw Things uses the loaded model; this script sends only the
prompt and a few basic settings.

Examples:
  gen-image.py "flat vector icon of a running shoe, teal background" design/icons/icon-1.png --icon
  gen-image.py "soft watercolor mountains at dawn" design/art/onboarding.png --width 1024 --height 1536
  gen-image.py "..." out.png --count 4      # writes out-1.png ... out-4.png with different seeds
"""

import argparse
import base64
import json
import os
import random
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

ICON_NEGATIVE = "text, letters, words, watermark, signature, border, frame, rounded corners, photo of a phone, mockup"


def generate(url, prompt, negative, width, height, steps, seed):
    payload = {
        "prompt": prompt,
        "negative_prompt": negative,
        "width": width,
        "height": height,
        "seed": seed,
    }
    if steps:
        payload["steps"] = steps
    req = urllib.request.Request(
        url.rstrip("/") + "/sdapi/v1/txt2img",
        data=json.dumps(payload).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(req, timeout=900) as resp:
        data = json.load(resp)
    images = data.get("images") or []
    if not images:
        raise RuntimeError("Draw Things returned no image")
    b64 = images[0].split(",", 1)[-1]  # tolerate a data: prefix
    return base64.b64decode(b64)


def flatten_icon(path):
    """App icons must be 1024x1024 with no transparency. A JPEG round trip drops the alpha channel."""
    with tempfile.TemporaryDirectory() as tmp:
        jpg = os.path.join(tmp, "flat.jpg")
        subprocess.run(["sips", "-z", "1024", "1024", path], check=True, capture_output=True)
        subprocess.run(["sips", "-s", "format", "jpeg", "-s", "formatOptions", "100", path, "--out", jpg],
                       check=True, capture_output=True)
        subprocess.run(["sips", "-s", "format", "png", jpg, "--out", path], check=True, capture_output=True)


def server_up(url):
    try:
        urllib.request.urlopen(url, timeout=3)
        return True
    except urllib.error.HTTPError:
        return True  # it answered, even if not with 200
    except Exception:
        return False


def ensure_server(url, wait=90):
    """If Draw Things isn't answering, launch it in the background and wait for its API server."""
    if server_up(url):
        return
    print("Draw Things isn't answering; launching it...", file=sys.stderr)
    subprocess.run(["open", "-g", "-a", "Draw Things"], check=False)
    for _ in range(wait // 3):
        time.sleep(3)
        if server_up(url):
            time.sleep(5)  # give it a moment to finish loading the model
            return
    sys.exit(f"Launched Draw Things, but nothing answered at {url} after {wait}s. "
             "Open Draw Things > Settings and make sure API Server is turned on.")


def main():
    p = argparse.ArgumentParser(description="Generate an image with Draw Things")
    p.add_argument("prompt")
    p.add_argument("out", help="output .png path")
    p.add_argument("--negative", default="", help="negative prompt (ignored by models that don't use one)")
    p.add_argument("--width", type=int, default=1024)
    p.add_argument("--height", type=int, default=1024)
    p.add_argument("--steps", type=int, default=0, help="0 = use the app's current setting")
    p.add_argument("--seed", type=int, default=-1, help="-1 = random")
    p.add_argument("--count", type=int, default=1, help="how many variations to make")
    p.add_argument("--icon", action="store_true", help="square 1024, no transparency, icon-friendly negative prompt")
    p.add_argument("--url", default=os.environ.get("DRAWTHINGS_URL", "http://127.0.0.1:7860"))
    a = p.parse_args()

    if a.icon:
        a.width = a.height = 1024
        a.negative = ", ".join(x for x in (a.negative, ICON_NEGATIVE) if x)
    for dim in (a.width, a.height):
        if dim % 64:
            sys.exit(f"Width and height must be multiples of 64 (got {dim}).")

    os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
    base, ext = os.path.splitext(a.out)
    ext = ext or ".png"

    ensure_server(a.url)

    for i in range(a.count):
        seed = a.seed if (a.seed >= 0 and a.count == 1) else random.randint(0, 2**31 - 1)
        out = a.out if a.count == 1 else f"{base}-{i + 1}{ext}"
        try:
            png = generate(a.url, a.prompt, a.negative, a.width, a.height, a.steps, seed)
        except urllib.error.URLError as e:
            sys.exit(f"Can't reach Draw Things at {a.url} ({e.reason}). "
                     "Is the app open, a model loaded, and Settings > API Server turned on?")
        with open(out, "wb") as f:
            f.write(png)
        if a.icon:
            flatten_icon(out)
        print(f"{out}  seed={seed}")


if __name__ == "__main__":
    main()
