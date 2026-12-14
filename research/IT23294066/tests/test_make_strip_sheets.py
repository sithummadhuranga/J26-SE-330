import math
import os
import tempfile
import unittest

import numpy as np

import common  # noqa: F401
import make_strip_sheets as SS

PPM = SS.PX_PER_MM


def dark_run(line, lo_mm, hi_mm):
    """Length in mm of the dark run of a row or column of pixels between two positions."""
    idx = np.where(line[int(lo_mm * PPM):int(hi_mm * PPM)].sum(axis=1) < 60)[0]
    return (idx.max() + 1 - idx.min()) / PPM if len(idx) else 0.0


class StripSpecTest(unittest.TestCase):
    def test_the_spec_is_consistent(self):
        s = SS.SPEC
        side, margin, spacing = s["marker"]["side_mm"], s["margin_mm"], s["spacing_mm"]
        self.assertEqual(s["strip_mm"], [side + 2 * margin, spacing + side + 2 * margin])
        (ax, ay), (bx, by) = s["marker_centres_mm"]
        self.assertEqual((ax, ay, bx, by), (margin + side / 2, margin + side / 2, margin + side / 2, margin + side / 2 + spacing))
        self.assertAlmostEqual(s["marker"]["frame_mm"] / side, 0.1)            # the sticker's proportions
        g = s["grey_patch"]
        self.assertEqual(g["centre_mm"], [ax, (ay + by) / 2])
        self.assertGreater((by - ay) - side - g["size_mm"], 0)                  # the patch does not touch the markers


class StripSheetTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.img, cls.info = SS.build_strip_sheet()
        cls.arr = np.array(cls.img)

    def test_page_is_a4_at_600_dpi(self):
        self.assertEqual(self.img.size, (4961, 7016))

    def test_every_strip_has_two_12_mm_markers_30_mm_apart_with_a_1_2_mm_frame(self):
        self.assertGreaterEqual(len(self.info["strips"]), 12)
        for st in self.info["strips"]:
            ox, oy = st["origin"]
            for cx, cy in SS.SPEC["marker_centres_mm"]:
                row = self.arr[int((oy + cy - 6 + 0.6) * PPM)]                     # through the top frame bar
                self.assertAlmostEqual(dark_run(row, ox + cx - 7, ox + cx + 7), 12.0, delta=0.06)
                mid = self.arr[int((oy + cy) * PPM)]                                # through the middle: left frame bar only
                bar = np.where(mid[int((ox + cx - 7) * PPM):int((ox + cx) * PPM)].sum(axis=1) < 60)[0]
                self.assertAlmostEqual(len(bar) / PPM, 1.2, delta=0.06)
                self.assertTrue((self.arr[int((oy + cy) * PPM), int((ox + cx) * PPM)] == 255).all())   # white inside
            col = self.arr[:, int((ox + 8.5 - 5.5) * PPM)]                          # down through both left frame bars
            idx = np.where(col[int(oy * PPM):int((oy + 47) * PPM)].sum(axis=1) < 60)[0] / PPM
            runs = np.split(idx, np.where(np.diff(idx) > 0.5)[0] + 1)
            self.assertEqual(len(runs), 2)
            self.assertAlmostEqual(runs[1][0] - runs[0][0], 30.0, delta=0.06)

    def test_half_the_strips_carry_the_grey_patch_and_it_has_the_stand_in_grey(self):
        with_grey = [st for st in self.info["strips"] if st["grey"]]
        self.assertEqual(len(with_grey) * 2, len(self.info["strips"]))
        ox, oy = with_grey[0]["origin"]
        cx, cy = SS.SPEC["grey_patch"]["centre_mm"]
        self.assertEqual(tuple(int(v) for v in self.arr[int((oy + cy) * PPM), int((ox + cx) * PPM)]),
                         tuple(SS.SPEC["grey_patch"]["srgb"]))
        ox, oy = [st for st in self.info["strips"] if not st["grey"]][0]["origin"]
        self.assertTrue((self.arr[int((oy + cy) * PPM), int((ox + cx) * PPM)] == 255).all())

    def test_cut_lines_are_light_so_a_finder_never_takes_them_for_a_frame(self):
        ox, oy = self.info["strips"][0]["origin"]
        line = self.arr[int((oy + 20) * PPM), int((ox - 0.5) * PPM):int((ox + 0.5) * PPM)]
        self.assertGreaterEqual(int(line.min()), 150)

    def test_strips_do_not_overlap_and_stay_on_the_page(self):
        w, h = SS.SPEC["strip_mm"]
        boxes = [(st["origin"][0], st["origin"][1], st["origin"][0] + w, st["origin"][1] + h) for st in self.info["strips"]]
        for i, a in enumerate(boxes):
            self.assertTrue(a[0] >= 5 and a[1] >= 5 and a[2] <= 205 and a[3] <= 292)
            for b in boxes[i + 1:]:
                self.assertTrue(a[2] + 3 <= b[0] or b[2] + 3 <= a[0] or a[3] + 3 <= b[1] or b[3] + 3 <= a[1])

    def test_the_scale_bar_is_100_mm(self):
        bar = self.info["bar"]
        row = self.arr[int((bar["y"] + 0.3) * PPM)]
        self.assertAlmostEqual(dark_run(row, bar["x"] - 1, bar["x"] + 101), 100.0, delta=0.4)   # ticks are 0.3 mm wide


class TargetSheetTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.img, cls.info = SS.build_target_sheet()
        cls.arr = np.array(cls.img)

    def test_the_counted_areas_match_the_drawn_shapes(self):
        a = self.info["areas"]
        self.assertAlmostEqual(a["circle_100"], 100.0, delta=1.0)
        self.assertAlmostEqual(a["circle_400"], 400.0, delta=2.0)
        self.assertAlmostEqual(a["rectangle_1000"], 1000.0, delta=3.0)
        self.assertAlmostEqual(a["triangle_600"], 600.0, delta=3.0)

    def test_every_shape_has_room_for_a_strip_on_both_sides(self):
        need = 10.0 + SS.SPEC["strip_mm"][0]                    # the far end of the placement gap, plus a strip
        for name, (x0, y0, x1, y1) in self.info["shape_boxes"].items():
            self.assertGreaterEqual(x0 - need, 5.0, name)
            self.assertLessEqual(x1 + need, min(lx for lx, _, _, _ in self.info["label_boxes"]) - 2, name)
        centres = sorted((y0 + y1) / 2 for _, y0, _, y1 in self.info["shape_boxes"].values())
        self.assertGreaterEqual(min(np.diff(centres)), SS.SPEC["strip_mm"][1] + 5)   # strips beside neighbours never collide

    def test_the_target_sheet_has_no_dark_frame_a_finder_could_mistake_for_a_marker(self):
        shapes = np.zeros(self.arr.shape[:2], bool)
        for x0, y0, x1, y1 in self.info["shape_boxes"].values():
            shapes[int(y0 * PPM):int(y1 * PPM), int(x0 * PPM):int(x1 * PPM)] = True
        dark = (self.arr.sum(axis=2) < 150) & shapes
        self.assertEqual(int(dark.sum()), 0)                    # the shapes are red, not dark

    def test_main_writes_both_sheets(self):
        d = tempfile.mkdtemp()
        SS.main(["--out-dir", d])
        for name in ("strip_sheet_a4", "target_sheet_a4"):
            self.assertTrue(os.path.exists(os.path.join(d, name + ".pdf")))
            self.assertTrue(os.path.exists(os.path.join(d, name + ".png")))


if __name__ == "__main__":
    unittest.main()
