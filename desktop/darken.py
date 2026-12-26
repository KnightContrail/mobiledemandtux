#!/usr/bin/env python3
"""Makes the grey ChromeOS theme near-black.

    darken.py IN.colors OUT.colors     colour scheme
    darken.py --theme DIR              every SVG in a theme folder
    darken.py --picture IN.jpg OUT.jpg wallpaper
"""
import gzip
import re
import sys
from pathlib import Path


def deeper(r, g, b):
    """Dark greys get much darker. Text and accent colours stay as they are."""
    if max(r, g, b) > 110 or max(r, g, b) - min(r, g, b) > 24:
        return r, g, b
    # 40 (window) -> 14, 48 -> 18, 77 (button) -> 34
    return tuple(round(c * 0.35 if c <= 40 else 14 + (c - 40) * 0.54) for c in (r, g, b))


def scheme(text):
    lines = []
    for line in text.splitlines():
        m = re.fullmatch(r"((?:Background|active|inactive)\w+)=(\d+),(\d+),(\d+)", line)
        if m:
            line = m[1] + "=" + ",".join(map(str, deeper(*map(int, m.groups()[1:]))))
        lines.append(line)
    return "\n".join(lines).replace("ColorScheme=ChromeOSDark", "ColorScheme=T1550Dark") \
        .replace("Name=ChromeOSDark", "Name=T1550 Dark") + "\n"


def svg(text):
    def swap(m):
        value = m[2]
        if len(value) == 3:
            value = "".join(c * 2 for c in value)
        return m[1] + "#%02x%02x%02x" % deeper(*bytes.fromhex(value))
    return re.sub(r"((?:fill|stop-color|background-color)\s*[:=]\s*\"?)#([0-9a-fA-F]{6}|[0-9a-fA-F]{3})\b", swap, text)


def main(args):
    if args[0] == "--theme":
        for path in Path(args[1]).rglob("*.svg*"):
            if "icons" in path.parts[-2:]:
                continue
            packed = path.suffix == ".svgz"
            text = (gzip.decompress(path.read_bytes()) if packed else path.read_bytes()).decode()
            data = svg(text).encode()
            path.write_bytes(gzip.compress(data, mtime=0) if packed else data)
    elif args[0] == "--picture":
        from PySide6.QtGui import QColor, QImage, QPainter
        image = QImage(args[1])
        # No colour: the theme is near-black, and the original picture has yellow in it.
        image = image.convertToFormat(QImage.Format.Format_Grayscale8).convertToFormat(QImage.Format.Format_RGB32)
        painter = QPainter(image)
        painter.fillRect(image.rect(), QColor(8, 9, 11, 200))
        painter.end()
        if not image.save(args[2], "JPG", 92):
            raise SystemExit("Could not save the wallpaper")
    else:
        Path(args[1]).write_text(scheme(Path(args[0]).read_text()))


if __name__ == "__main__":
    main(sys.argv[1:])
