#!/bin/bash
# Copies an image from Draw Things into an app's design/ folder and, for icons, makes it App Store-ready.
#
#   finish-image.sh <source> <dest.png> [--icon]
#
# <source> is a local file (such as the tool-results PNG Claude Code saves for an MCP result)
# or a Draw Things media URL (http://127.0.0.1:7861/media/N).
# --icon: resize to 1024x1024 and remove transparency (the App Store refuses icons with an alpha channel).

set -u
src="${1:-}"; dest="${2:-}"; icon=0
[ "${3:-}" = "--icon" ] && icon=1
[ -n "$src" ] && [ -n "$dest" ] || { sed -n '4,9p' "$0"; exit 2; }
case "$dest" in *.png) ;; *) echo "Destination must end in .png"; exit 2 ;; esac

mkdir -p "$(dirname "$dest")"
work="$(mktemp -d)"
tmp="$work/image.png"
trap 'rm -rf "$work"' EXIT

case "$src" in
  http://127.0.0.1:*|http://localhost:*)
    hdr=()
    [ -n "${DRAWTHINGS_SECRET:-}" ] && hdr=(-H "Authorization: Bearer $DRAWTHINGS_SECRET")
    curl -sf -m 60 ${hdr[@]+"${hdr[@]}"} -o "$tmp" "$src" || { echo "Couldn't download $src (is Draw Things still open?)"; exit 1; } ;;
  http*) echo "Only local Draw Things URLs are allowed."; exit 1 ;;
  *) [ -f "$src" ] || { echo "No file at $src"; exit 1; }; cp "$src" "$tmp" ;;
esac

# Make sure it's really a PNG (Draw Things may send other formats).
sips -s format png "$tmp" --out "$tmp" >/dev/null 2>&1 || { echo "Not an image: $src"; exit 1; }

if [ "$icon" -eq 1 ]; then
  sips -z 1024 1024 "$tmp" >/dev/null
  sips -s format jpeg -s formatOptions 100 "$tmp" --out "${tmp%.png}.jpg" >/dev/null
  sips -s format png "${tmp%.png}.jpg" --out "$tmp" >/dev/null
fi

cp "$tmp" "$dest"
w=$(sips -g pixelWidth "$dest" 2>/dev/null | awk '/pixelWidth/{print $2}')
h=$(sips -g pixelHeight "$dest" 2>/dev/null | awk '/pixelHeight/{print $2}')
a=$(sips -g hasAlpha "$dest" 2>/dev/null | awk '/hasAlpha/{print $2}')
echo "✔ $dest (${w}x${h}, alpha: ${a:-unknown})"
