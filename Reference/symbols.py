#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0-or-later
"""Builds the editor's own symbols on a template that the SF Symbols app exports.

    python3 -I Reference/symbols.py [--check]

Each symbol is drawn below as strokes on a 24-point grid. The SF Symbols app wants outlines, in three weights whose
paths have the same points, so each piece of a stroke becomes a bar with round ends. The bars overlap, which a symbol
may do. The app's own command-line tool exports the template, so its guides are always the installed version's.
"""

import json
import math
import pathlib
import re
import subprocess
import sys
import tempfile

TOOL = "/Applications/SF Symbols.app/Contents/Executables/sfsymbols"
CATALOG = pathlib.Path(__file__).parent.parent / "Engine/Sources/RadiantInterface/Symbols.xcassets"

# Units of the template for one of the grid, the middle of a capital letter, and the space beside a symbol.
SCALE, MIDDLE, MARGIN = 4.0, -35.23, 9.77

# The weights a template holds, with the width of their strokes in the template's units (as Apple's `cube` has them).
WEIGHTS = {"Black-S": 13.2, "Regular-S": 7.2, "Ultralight-S": 2.0}


def curve(start, first, second, end, part):
    """Returns the point that a curve with two control points has reached after a part of its way."""
    rest = 1 - part
    return tuple(rest ** 3 * a + 3 * rest * rest * part * b + 3 * rest * part * part * c + part ** 3 * d
                 for a, b, c, d in zip(start, first, second, end))


# Layers from the back to the front: level of the hierarchy, filled shapes, and strokes. All on the 24-point grid.
SYMBOLS = {
    # A box with a plus, as `plans/symbols/brush.draw.svg` sketches it.
    "brush.draw": [
        ("primary", [], [
            [(10.5, 3.5), (17.5, 7), (17.5, 13)],
            [(10.5, 3.5), (3.5, 7), (3.5, 15), (10.5, 18.5), (12.5, 17.5)],
            [(3.5, 7), (10.5, 10.5), (17.5, 7)],
            [(10.5, 10.5), (10.5, 18.5)],
            [(18, 16), (18, 22)],
            [(15, 19), (21, 19)],
        ])
    ],
    # A square that a line cuts, with the part that goes filled, as `plans/symbols/brush.clip.svg` sketches it.
    "brush.clip": [
        ("secondary", [[(4.5, 19.5), (18.5, 5.5), (18.5, 19.5)]], []),
        ("primary", [], [
            [(9.5, 5.5), (4.5, 5.5), (4.5, 19.5), (18.5, 19.5), (18.5, 14.5)],
            [(3, 21.5), (21.5, 3)],
        ]),
    ],
    # A square with a dot on each corner, as `plans/symbols/vertex.svg` sketches it.
    "vertex": [
        ("primary", [
            [(x + 2.4 * math.cos(math.pi * i / 8), y + 2.4 * math.sin(math.pi * i / 8)) for i in range(16)]
            for x, y in [(5, 5), (19, 5), (5, 19), (19, 19)]
        ], [
            [(7.5, 5), (16.5, 5)],
            [(19, 7.5), (19, 16.5)],
            [(16.5, 19), (7.5, 19)],
            [(5, 16.5), (5, 7.5)],
        ])
    ],
    # A square whose upper edge is thick, as `plans/symbols/edge.svg` sketches it.
    "edge": [
        ("primary", [[(3.2, 3.2), (20.8, 3.2), (20.8, 6.6), (3.2, 6.6)]], [[(5, 5), (5, 19), (19, 19), (19, 5)]])
    ],
    # A box whose top is filled, as `plans/symbols/face.svg` sketches it.
    "face": [
        ("primary", [[(12, 3), (20.5, 7.5), (12, 12), (3.5, 7.5)]], [
            [(12, 3), (20.5, 7.5), (20.5, 16.5), (12, 21), (3.5, 16.5), (3.5, 7.5), (12, 3)],
            [(12, 12), (12, 21)],
            [(12, 12), (20.5, 7.5)],
            [(12, 12), (3.5, 7.5)],
        ])
    ],
    # A bent sheet, as `plans/symbols/patch.svg` sketches it.
    "patch": [
        ("primary", [], [
            [curve((3.5, y), (8, y - 6.5), (16, y - 6.5), (20.5, y), i / 12) for i in range(13)]
            for y in (9.5, 14.5, 20)
        ] + [
            [(3.5, 9.5), (3.5, 20)],
            [(20.5, 9.5), (20.5, 20)],
            [(12, 4.7), (12, 15.2)],
        ])
    ],
    # A room with a gap, and an arrow out of it, as `plans/symbols/leak.svg` sketches it.
    "leak": [
        ("primary", [], [
            [(9, 4), (4, 4), (4, 20), (20, 20), (20, 14)],
            [(20, 7), (20, 4), (15, 4)],
            [curve((8.5, 15.5), (10.5, 10.5), (14, 13), (21.5, 9.5), i / 12) for i in range(13)],
            [(18.5, 8), (21.7, 9.4), (20.3, 12.6)],
        ])
    ],
    # A square in a square, as `plans/symbols/brush.hollow.svg` sketches it.
    "brush.hollow": [
        ("primary", [], [
            [(4, 4), (20, 4), (20, 20), (4, 20), (4, 4)],
            [(8.5, 8.5), (15.5, 8.5), (15.5, 15.5), (8.5, 15.5), (8.5, 8.5)],
        ])
    ],
    # Two squares with one outline, as `plans/symbols/brush.merge.svg` sketches them.
    "brush.merge": [
        ("secondary", [[(4, 4), (15, 4), (15, 9), (20, 9), (20, 20), (9, 20), (9, 15), (4, 15)]], []),
        ("primary", [], [[(4, 4), (15, 4), (15, 9), (20, 9), (20, 20), (9, 20), (9, 15), (4, 15), (4, 4)]]),
    ],
    # A square with another one cut out of it, as `plans/symbols/brush.subtract.svg` sketches them.
    "brush.subtract": [
        ("primary", [], [
            [(15, 9), (15, 4), (4, 4), (4, 15), (9, 15)],
            [(9, 9), (20, 9), (20, 20), (9, 20), (9, 9)],
        ])
    ],
    # Two squares whose common part is filled, as `plans/symbols/brush.intersect.svg` sketches them.
    "brush.intersect": [
        ("primary", [[(9, 9), (15, 9), (15, 15), (9, 15)]], [
            [(4, 4), (15, 4), (15, 15), (4, 15), (4, 4)],
            [(9, 9), (20, 9), (20, 20), (9, 20), (9, 9)],
        ])
    ],
    # Tiles with a lock, as `plans/symbols/texture.lock.svg` sketches it.
    "texture.lock": [
        ("primary", [[(14.4, 16.8), (22.2, 16.8), (22.2, 22.4), (14.4, 22.4)]], [
            [(20, 11), (20, 4), (4, 4), (4, 20), (11, 20)],
            [(12, 4), (12, 11)],
            [(4, 12), (11, 12)],
            [(16, 17), (16, 15.2)]
            + [(18.3 - 2.3 * math.cos(math.pi * i / 8), 15.2 - 2.3 * math.sin(math.pi * i / 8)) for i in range(1, 8)]
            + [(20.6, 15.2), (20.6, 17)],
        ])
    ],
}


def bar(start, end, width):
    """Returns a bar with round ends as a closed path, with the same points in every weight."""
    radius = width / 2
    length = math.dist(start, end)
    along = ((end[0] - start[0]) / length * radius, (end[1] - start[1]) / length * radius)
    across = (-along[1], along[0])
    k = 0.5522847498

    def at(middle, a, b):
        return f"{middle[0] + along[0] * a + across[0] * b:.4f} {middle[1] + along[1] * a + across[1] * b:.4f}"

    return (
        f"M{at(start, 0, -1)}L{at(end, 0, -1)}"
        f"C{at(end, k, -1)} {at(end, 1, -k)} {at(end, 1, 0)}C{at(end, 1, k)} {at(end, k, 1)} {at(end, 0, 1)}"
        f"L{at(start, 0, 1)}"
        f"C{at(start, -k, 1)} {at(start, -1, k)} {at(start, -1, 0)}"
        f"C{at(start, -1, -k)} {at(start, -k, -1)} {at(start, 0, -1)}Z"
    )


def drawing(layers, width):
    """Returns a symbol's paths in one weight, and how wide it is with its margins."""
    points = [point for _, fills, strokes in layers for line in fills + strokes for point in line]
    left, right = min(x for x, _ in points), max(x for x, _ in points)
    top, bottom = min(y for _, y in points), max(y for _, y in points)

    def place(point):
        return (
            (point[0] - left) * SCALE + width / 2 + MARGIN,
            (point[1] - (top + bottom) / 2) * SCALE + MIDDLE,
        )

    paths = []
    for index, (level, fills, strokes) in enumerate(layers):
        # Every shape goes round the same way, so that shapes that overlap add up.
        text = "".join(
            "M" + "L".join(f"{x:.4f} {y:.4f}" for x, y in map(place, reversed(fill))) + "Z" for fill in fills)
        for line in strokes:
            text += "".join(bar(place(a), place(b), width) for a, b in zip(line, line[1:]))
        name = f"monochrome-{index} multicolor-{index}:tintColor hierarchical-{index}:{level}"
        paths.append(f'   <path class="{name} SFSymbolsPreviewWireframe" d="{text}"/>')
    return "\n".join(paths), (right - left) * SCALE + width + 2 * MARGIN


def symbol(template, name, layers):
    """Returns a template with a symbol in place of the one it was exported with."""
    text = re.sub(r"<style>.*?</style>", "<style>.SFSymbolsPreviewWireframe {fill:none;opacity:1.0;stroke:black;"
                  "stroke-width:0.5}\n</style>", template, count=1, flags=re.S)
    text = re.sub(r"<!--symbol: .*?-->", f"<!--symbol: {name}-->", text, count=1, flags=re.S)
    text = re.sub(r'(id="descriptive-name"[^>]*>)[^<]*', rf"\g<1>Generated from {name}", text)
    # The small pictures of the exported symbol beside the notes.
    text = re.sub(r'  <g transform="matrix\([^"]*\)">\s*<path[^>]*/>\s*</g>\n', "", text)
    for weight, width in WEIGHTS.items():
        paths, advance = drawing(layers, width)
        start = float(re.search(rf'<line id="left-margin-{weight}"[^>]* x1="([\d.]+)"', text).group(1))
        for side, x in (("left", start), ("right", start + advance)):
            text = re.sub(
                rf'(<line id="{side}-margin-{weight}"[^>]*) x1="[\d.]+" x2="[\d.]+"', rf'\g<1> x1="{x:g}" x2="{x:g}"',
                text)
        text, count = re.subn(
            rf'(<g id="{weight}"[^>]*>).*?</g>', lambda found: f"{found.group(1)}\n{paths}\n  </g>", text, flags=re.S)
        assert count == 1, f"The template has no {weight}."
    return text


def main():
    """Writes the asset catalog, or compares it with what would be written."""
    with tempfile.TemporaryDirectory() as folder:
        path = pathlib.Path(folder) / "square.svg"
        subprocess.run([TOOL, "export", "square", "--output", str(path), "--quiet"], check=True)
        template = path.read_text()
    info = {"info": {"author": "xcode", "version": 1}}
    files = {"Contents.json": json.dumps(info, indent=2) + "\n"}
    for name, layers in SYMBOLS.items():
        contents = info | {"symbols": [{"filename": f"{name}.svg", "idiom": "universal"}]}
        files[f"{name}.symbolset/Contents.json"] = json.dumps(contents, indent=2) + "\n"
        files[f"{name}.symbolset/{name}.svg"] = symbol(template, name, layers)
    changed = 0
    for name, text in files.items():
        path = CATALOG / name
        if path.exists() and path.read_text() == text:
            continue
        changed += 1
        if "--check" not in sys.argv:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
    print(f"symbols.py: {len(SYMBOLS)} symbols, {changed} files differed.")
    return 1 if changed and "--check" in sys.argv else 0


if __name__ == "__main__":
    sys.exit(main())
