"""Text rasteriser for baked world art (truck lettering, signboards).

Pillow in this toolchain has no complex-script layout (no libraqm), so
Devanagari conjuncts and matras would break. Text is shaped with HarfBuzz
(uharfbuzz, the same engine Godot uses), the glyph outlines are flattened, and
the fill uses the non-zero winding rule (variable Noto fonts have overlapping
contours, which even-odd filling would punch holes into).

    t = HBFont(FONT_DEVANAGARI, wght=800)
    mask = t.render("आईचा आशीर्वाद", height_px=120)     # float32 0..1, tight box
"""
from __future__ import annotations

from pathlib import Path

import numpy as np
import uharfbuzz as hb
from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
FONTS = ROOT / "game" / "Assets" / "Fonts"
FONT_LATIN = FONTS / "NotoSans-Variable.ttf"
FONT_DEVANAGARI = FONTS / "NotoSansDevanagari-Variable.ttf"


class _Pen:
    def __init__(self, ox: float, oy: float) -> None:
        self.ox, self.oy = ox, oy
        self.contours: list[list[tuple[float, float]]] = []
        self.cur: list[tuple[float, float]] = []

    def _p(self, p):
        return (p[0] + self.ox, p[1] + self.oy)

    def moveTo(self, p):
        if self.cur:
            self.contours.append(self.cur)
        self.cur = [self._p(p)]

    def lineTo(self, p):
        self.cur.append(self._p(p))

    def qCurveTo(self, *pts):
        # TrueType implied on-curve points between consecutive off-curve points.
        pts = [self._p(p) for p in pts]
        start = self.cur[-1]
        offs, end = pts[:-1], pts[-1]
        segs = []
        for i, c in enumerate(offs):
            e = end if i == len(offs) - 1 else ((c[0] + offs[i + 1][0]) / 2, (c[1] + offs[i + 1][1]) / 2)
            segs.append((c, e))
        for c, e in segs:
            for k in range(1, 9):
                t = k / 8
                a = (1 - t) ** 2
                b = 2 * (1 - t) * t
                d = t * t
                self.cur.append((a * start[0] + b * c[0] + d * e[0], a * start[1] + b * c[1] + d * e[1]))
            start = e

    def curveTo(self, *pts):
        pts = [self._p(p) for p in pts]
        s = self.cur[-1]
        c1, c2, e = pts[-3], pts[-2], pts[-1]
        for k in range(1, 11):
            t = k / 10
            mt = 1 - t
            self.cur.append((mt ** 3 * s[0] + 3 * mt * mt * t * c1[0] + 3 * mt * t * t * c2[0] + t ** 3 * e[0],
                             mt ** 3 * s[1] + 3 * mt * mt * t * c1[1] + 3 * mt * t * t * c2[1] + t ** 3 * e[1]))

    def closePath(self):
        if self.cur:
            self.contours.append(self.cur)
        self.cur = []

    endPath = closePath


class HBFont:
    def __init__(self, path: Path, wght: int = 700, wdth: int | None = None) -> None:
        face = hb.Face(hb.Blob.from_file_path(str(path)))
        self.font = hb.Font(face)
        var = {"wght": wght}
        if wdth is not None:
            var["wdth"] = wdth
        self.font.set_variations(var)
        self.upem = face.upem

    def outline(self, text: str, tracking: float = 0.0):
        """Contours in font units (y up) and the advance width."""
        buf = hb.Buffer()
        buf.add_str(text)
        buf.guess_segment_properties()
        hb.shape(self.font, buf, {"kern": True, "liga": True})
        x = 0.0
        contours: list = []
        for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
            pen = _Pen(x + pos.x_offset, pos.y_offset)
            self.font.draw_glyph_with_pen(info.codepoint, pen)
            pen.closePath()
            contours += pen.contours
            x += pos.x_advance + tracking * self.upem
        return contours, x

    def render(self, text: str, height_px: int, tracking: float = 0.0) -> np.ndarray:
        """Alpha mask (float32 0..1), `height_px` = the font's ascender to
        descender line box, so strings rendered at one height share a scale
        and a baseline. Filled by FreeType's own non-zero rasteriser
        (fontTools FreeTypePen), with HarfBuzz doing the shaping."""
        from fontTools.pens.freetypePen import FreeTypePen
        ext = self.font.get_font_extents("ltr")
        asc, desc = ext.ascender, ext.descender
        scale = height_px / float(asc - desc)
        pen = FreeTypePen(None)
        buf = hb.Buffer()
        buf.add_str(text)
        buf.guess_segment_properties()
        hb.shape(self.font, buf, {"kern": True, "liga": True})
        x = 0.0
        from fontTools.pens.transformPen import TransformPen
        for info, pos in zip(buf.glyph_infos, buf.glyph_positions):
            tp = TransformPen(pen, (1, 0, 0, 1, x + pos.x_offset, pos.y_offset))
            self.font.draw_glyph_with_pen(info.codepoint, tp)
            x += pos.x_advance + tracking * self.upem
        w = int(x * scale) + 4
        a = pen.array(width=w, height=height_px, transform=(scale, 0, 0, scale, 2, -desc * scale), evenOdd=False)
        a = np.asarray(a, np.float32)
        if a.max() > 1.0:
            a = a / 255.0
        cols = np.where(a.max(axis=0) > 0.01)[0]
        if cols.size:
            a = a[:, max(cols[0] - 1, 0): cols[-1] + 2]
        return a
