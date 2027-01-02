import math
import unittest
from types import SimpleNamespace

import numpy as np

import common  # noqa: F401
import reference_layouts as RL
import render_plane as RP
import sticker_finder as STK
import strip_finder as SF


class CoverageTest(unittest.TestCase):
    def test_a_drawn_square_has_exactly_its_own_area_wherever_it_lies_and_however_it_is_turned(self):
        # cv2.fillPoly drew every edge 0.45-0.68 px too far out, which biased experiments 3 and 3b
        rng = np.random.default_rng(0)
        for _ in range(20):
            a = rng.uniform(0, math.pi / 2)
            r = np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])
            q = np.array([[-60, -60], [60, -60], [60, 60], [-60, 60]], float) @ r.T + 150 + rng.uniform(0, 1, 2)
            for poly in (q, q[::-1]):                                   # either direction round the square
                cov, (x0, y0) = RP.coverage(poly, (300, 300))
                self.assertAlmostEqual((math.sqrt(cov.sum()) - 120) / 2, 0.0, delta=0.01)
                ys, xs = np.mgrid[0:cov.shape[0], 0:cov.shape[1]]
                centre = [(xs * cov).sum() / cov.sum() + x0, (ys * cov).sum() / cov.sum() + y0]
                self.assertTrue(np.allclose(centre, q.mean(axis=0), atol=0.01))

    def test_a_shape_that_is_not_convex_is_refused(self):
        with self.assertRaises(ValueError):
            RP.coverage(np.array([[0, 0], [40, 0], [10, 10], [0, 40]], float), (60, 60))


class TruthTest(unittest.TestCase):
    """The simulated truth itself must be right: errors measured in these photos are then the references' own."""

    def scene(self):
        s = RP.Scene()
        RP.add_strip(s, (RP.CENTRE[0] - 28, RP.CENTRE[1]), 7.0, grey=True)
        RP.add_strip(s, (RP.CENTRE[0] + 28, RP.CENTRE[1]), -5.0, grey=False)
        return s

    def test_the_wound_mask_measured_with_the_true_camera_gives_the_true_area(self):
        for tilt, direction, ppm in ((0, 0, 8.0), (20, 70, 10.0), (40, 200, 12.0)):
            p = RP.render(self.scene(), RP.SKINS["dark"], tilt_deg=tilt, direction_deg=direction, px_per_mm=ppm)
            got = STK.area_mm2(p.wound_mask, SimpleNamespace(h_mm_to_px=p.plane_to_photo))
            self.assertLess(abs(got / p.wound_area_mm2 - 1), 0.001)

    def test_found_markers_are_neither_larger_nor_smaller_than_the_true_ones_on_average(self):
        side = lambda q: np.linalg.norm(q - np.roll(q, -1, axis=0), axis=1).mean()
        out = []
        for tilt, direction in ((0, 0), (20, 70), (30, 160)):
            p = RP.render(self.scene(), RP.SKINS["medium"], tilt_deg=tilt, direction_deg=direction)
            for m in SF.find_markers(p.rgb):
                true = min(p.marker_quads_px, key=lambda q: np.linalg.norm(q.mean(axis=0) - m.corners.mean(axis=0)))
                out.append((side(m.corners) - side(true)) / 2)
        self.assertEqual(len(out), 12)
        self.assertLess(abs(np.mean(out)), 0.1)                          # px per edge; it was +0.36 with fillPoly


if __name__ == "__main__":
    unittest.main()
