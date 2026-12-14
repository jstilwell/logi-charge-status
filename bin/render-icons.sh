#!/bin/bash
set -e

# Renders design/icons/appicon.svg into Resources/AppIcon.icns, every size from its own render. Uses
# headless Chrome, which draws SVG gradients and clip paths faithfully where ImageMagick doesn't.
#
#   ./bin/render-icons.sh

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
SVG="$PROJECT_DIR/design/icons/appicon.svg"
OUT="$PROJECT_DIR/Resources"

CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
if [ ! -x "$CHROME" ]; then
    echo "Error: Google Chrome is required at $CHROME"
    exit 1
fi

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# render <out.png> <size px>
render() {
    printf '<html><body style="margin:0;background:transparent"><img src="file://%s" width="%s" height="%s" style="display:block"></body></html>' \
        "$SVG" "$2" "$2" > "$WORK/render.html"
    "$CHROME" --headless=new --disable-gpu --hide-scrollbars --user-data-dir="$WORK/chrome" \
        --default-background-color=00000000 --force-device-scale-factor=1 \
        --window-size="$2,$2" --screenshot="$1" "file://$WORK/render.html" > /dev/null 2>&1
}

ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
    render "$ICONSET/icon_${size}x${size}.png" "$size"
    render "$ICONSET/icon_${size}x${size}@2x.png" "$((size * 2))"
done
iconutil -c icns "$ICONSET" -o "$OUT/AppIcon.icns"
mkdir -p "$PROJECT_DIR/docs/images"
cp "$ICONSET/icon_128x128@2x.png" "$PROJECT_DIR/docs/images/icon.png"

echo "Rendered $OUT/AppIcon.icns and docs/images/icon.png"
