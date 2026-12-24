#!/usr/bin/env python3
"""Makes the font of the 3D labels (assets/fonts/Baloo2Labels.ttf) from Baloo2.ttf.

3D labels use distance fields, and those go wrong where an outline crosses itself: the 8 of the
variable font turned into a white box. This cuts out the bold weight, merges the crossing outlines
and keeps only the characters the labels need.

Usage: pip install fonttools skia-pathops && python3 tools/make_label_font.py
"""
from pathlib import Path

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont
from fontTools.ttLib.removeOverlaps import removeOverlaps
from fontTools.varLib.instancer import instantiateVariableFont

FONTS = Path(__file__).resolve().parent.parent / "assets" / "fonts"
CHARS = "".join(chr(c) for c in range(0x20, 0x7F)) + "ÇĞİÖŞÜçğıöşü×…’₺"

font = TTFont(FONTS / "Baloo2.ttf")
missing = [c for c in CHARS if ord(c) not in font.getBestCmap()]
font = instantiateVariableFont(font, {"wght": 800})
options = Options()
options.name_IDs = ["*"]  # keeps the copyright and the license
subsetter = Subsetter(options)
subsetter.populate(text=CHARS)
subsetter.subset(font)
removeOverlaps(font)
font.save(FONTS / "Baloo2Labels.ttf")
print("%d glyphs, not in the font: %s" % (font["maxp"].numGlyphs, missing))
