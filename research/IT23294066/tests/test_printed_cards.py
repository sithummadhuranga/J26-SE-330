import math
import unittest

import cv2
import numpy as np

import common  # noqa: F401
import analyse_test_cards as AC
import curved_surface as CS
import make_test_cards as TC
import measure_test_cards as MC
import reference_layouts as RL
from area_simulation import lin_srgb, srgb_lin


def photo_of(name, area, diameter=None, tilt=0.0, direction=0.0, noise=2.0, black=None, patch=False):
    """A simulated phone photo of the card exactly as it is printed, and its true red area."""
    img, true = TC.build_card(name, area)
    if black is not None:                                          # a printer whose black comes out grey
        a = np.array(img)
        a[a.sum(axis=2) < 60] = black
        img = TC.Image.fromarray(a)
    lin = srgb_lin(np.array(img).astype(np.float32) / 255).astype(np.float32)
    lin = cv2.GaussianBlur(cv2.resize(lin, None, fx=20 / TC.PX_PER_MM, fy=20 / TC.PX_PER_MM, interpolation=cv2.INTER_AREA), (0, 0), 1)
    ph = cv2.GaussianBlur(CS.photograph(lin, lin.shape[1] / (img.width / TC.PX_PER_MM), diameter, tilt, direction) * 0.8, (0, 0), 1)
    rgb = lin_srgb(np.clip(ph, 0, 1)) * 255 + np.random.default_rng(0).normal(0, noise, ph.shape)
    out = np.clip(rgb, 0, 255).astype(np.uint8)
    if patch:                                                      # a bigger red thing in the background, like a tablecloth
        cv2.fillPoly(out, [np.array([[100, 100], [900, 150], [700, 400], [600, 250], [200, 700]])], (150, 30, 35))
    return out, true


class CurveTest(unittest.TestCase):
    def test_points_on_the_cylinder_lie_where_hand_geometry_puts_them(self):
        p, seen = CS.project(np.array([[0.0, 0.0], [31.5 * math.pi / 6, 10.0]]), 63.0)
        dist = RL.FOCAL_PX / 10
        z = dist + 31.5 * (1 - math.cos(math.pi / 6))                       # 30 degrees round a 63 mm pipe
        self.assertTrue(seen)
        self.assertTrue(np.allclose(p[0], (RL.IMAGE_W / 2, RL.IMAGE_H / 2)))
        self.assertTrue(np.allclose(p[1] - p[0], RL.FOCAL_PX * np.array([31.5 * 0.5, 10.0]) / z))
        self.assertFalse(CS.project(np.array([[60.0, 0.0]]), 63.0)[1])          # round the back

    def test_a_very_large_cylinder_is_flat_and_flat_has_no_error(self):
        a, _ = CS.project(np.array([[20.0, 30.0]]), None, 20, 50)
        b, _ = CS.project(np.array([[20.0, 30.0]]), 1e7, 20, 50)
        self.assertTrue(np.allclose(a, b, atol=1e-2))
        for name in CS.ARRANGEMENTS:
            e = CS.errors_pct(name, 400.0, None, 5, np.random.default_rng(0), finder_error=False)
            self.assertLess(np.abs(e).max(), 1e-6)

    def test_the_photograph_shows_a_point_where_project_puts_it(self):
        card = np.zeros((1200, 1000, 3), np.float32)
        cv2.circle(card, (700, 300), 12, (1, 1, 1), -1)
        at = np.array([[(700 - 499.5) / 10, (300 - 599.5) / 10]])
        for d in (None, 63.0):
            img = CS.photograph(card, 10.0, d, 15.0, 60.0)[..., 0]
            ys, xs = np.nonzero(img > 0.5)
            self.assertTrue(np.allclose([xs.mean(), ys.mean()], CS.project(at, d, 15.0, 60.0)[0][0], atol=1.0))


class CardTest(unittest.TestCase):
    def test_six_cards_with_true_sizes(self):
        pages, areas = TC.build_pages()
        self.assertEqual((len(pages), len(areas)), (2, 6))
        self.assertTrue(all(p.size == (4961, 7016) for p in pages))
        bar = np.array(pages[1])[int((297 / 2 + 30.3) * TC.PX_PER_MM)].sum(axis=1) < 60                 # a row through the bar
        x = np.nonzero(bar)[0] / TC.PX_PER_MM
        self.assertAlmostEqual(x[-1] - x[0], 100.0, delta=0.4)
        self.assertTrue(x[0] > 15 and x[-1] < 195)
        for key, a in areas.items():
            self.assertAlmostEqual(a / float(key.split("_")[-1]), 1.0, delta=0.006)

    def test_a_flat_photo_of_the_printed_card_is_identified_and_measured_within_half_a_percent(self):
        for name in TC.TESTED:
            rgb, true = photo_of(name, 400.0, tilt=20.0, direction=70.0)
            r = MC.measure(rgb, {f"{name}_400": true})
            self.assertEqual((r["status"], r["arrangement"], r["nominal"]), ("ok", name, 400.0))
            self.assertLess(abs(r["error_pct"]), 0.5, name)

    def test_on_a_pipe_both_references_are_found_and_the_strips_in_line_are_closer(self):
        err = {}
        for name in TC.TESTED:
            rgb, true = photo_of(name, 400.0, 63.0)
            r = MC.measure(rgb, {f"{name}_400": true})
            self.assertEqual((r["status"], r["arrangement"]), ("ok", name))
            err[name] = abs(r["error_pct"])
        self.assertLess(err["strips_inline"], err["sticker"])

    def test_a_photo_without_a_card_says_so(self):
        self.assertEqual(MC.measure(np.full((600, 800, 3), 120, np.uint8), {})["status"], "no red disc")


class RevisedTest(unittest.TestCase):
    """What real photos showed: a grey print and red things around the card."""

    def test_a_grey_printed_black_is_lost_by_the_planned_rule_and_found_by_the_revised_one(self):
        for name in TC.TESTED:
            rgb, true = photo_of(name, 400.0, black=(78, 78, 78))
            areas = {f"{name}_400": true}
            if name == "sticker":                      # its wide window loses the frame; the strips' narrow window keeps it here
                self.assertNotEqual(MC.measure(rgb, areas)["status"], "ok", name)
            r = MC.measure(rgb, areas, revised=True)
            self.assertEqual((r["status"], r["arrangement"], r["nominal"]), ("ok", name, 400.0))
            self.assertLess(abs(r["error_pct"]), 1.0, name)

    def test_the_disc_beside_the_reference_is_taken_not_a_larger_red_patch_elsewhere(self):
        rgb, true = photo_of("sticker", 400.0, patch=True)
        self.assertGreater(abs(MC.measure(rgb, {f"sticker_{a:.0f}": a for a in CS.AREAS})["error_pct"]), 5.0)
        r = MC.measure(rgb, {"sticker_400": true}, revised=True)
        self.assertLess(abs(r["error_pct"]), 0.5)


class LayoutTest(unittest.TestCase):
    """The disc is looked for where the card's design puts it."""

    def test_flat_cards_are_measured_within_half_a_percent_beside_a_larger_red_patch(self):
        for name in TC.TESTED:
            for area in CS.AREAS:
                rgb, true = photo_of(name, area, tilt=20.0, direction=70.0, patch=True)
                r = MC.measure(rgb, {f"{name}_{area:.0f}": true}, layout=True)
                self.assertEqual((r["status"], r["arrangement"], r["nominal"]), ("ok", name, area))
                self.assertLess(abs(r["error_pct"]), 0.5, (name, area))

    def test_a_pale_disc_that_the_fixed_redness_limit_loses_is_found(self):
        rgb, true = photo_of("strips_inline", 400.0)
        grey = rgb.mean(axis=2, keepdims=True)
        pale = np.clip(grey + 0.25 * (rgb - grey), 0, 255).astype(np.uint8)
        areas = {"strips_inline_400": true}
        self.assertEqual(MC.measure(pale, areas, revised=True)["status"], "no red disc")
        r = MC.measure(pale, areas, layout=True)
        self.assertEqual(r["status"], "ok")
        self.assertLess(abs(r["error_pct"]), 1.0)

    def test_a_card_without_a_disc_or_a_photo_without_a_card_says_so(self):
        rgb, _ = photo_of("strips_inline", 400.0)
        grey = np.repeat(rgb.min(axis=2, keepdims=True), 3, axis=2)
        self.assertEqual(MC.measure(grey, {}, layout=True)["status"], "no red disc")
        self.assertIn("no sticker", MC.measure(np.full((600, 800, 3), 120, np.uint8), {}, layout=True)["status"])


class AnalysisTest(unittest.TestCase):
    def rows(self, sticker, strips):
        return [dict(status="ok", phone=p, condition=c, nominal=str(a), arrangement=n, error_pct=str(s * (v + 0.1 * k + 0.01 * a / 100)))
                for p in "xy" for c in AC.FLAT + AC.CURVED for a in (100.0, 400.0, 1000.0) for k, s in ((0, 1), (1, -1))
                for n, v in ((AC.A, sticker[c in AC.CURVED]), (AC.B, strips[c in AC.CURVED]))]

    def test_the_verdicts_follow_the_written_rules(self):
        v = AC.verdicts(self.rows((1.0, 12.0), (1.5, 3.0)))
        self.assertEqual((v["curved"]["holds"], v["flat"]["holds"]), (True, True))
        self.assertAlmostEqual(v["curved"]["interval"][0], -9.0)
        v = AC.verdicts(self.rows((1.0, 3.0), (3.5, 3.0)))
        self.assertEqual((v["curved"]["holds"], v["flat"]["holds"]), (False, False))

    def test_a_question_is_not_answered_when_the_strips_are_measured_in_too_few_photos(self):
        rows = self.rows((1.0, 12.0), (1.5, 3.0))
        lost = [r for r in rows if r["condition"] in AC.CURVED and r["arrangement"] == AC.B][:4]    # 20 of 24 left
        for r in lost:
            r.update(status="no red disc", arrangement="", error_pct="")
        v = AC.verdicts(rows)
        self.assertEqual((v["curved"]["answered"], v["curved"]["holds"]), (False, False))
        self.assertAlmostEqual(v["curved"]["share"][AC.B], 20 / 24)
        self.assertTrue(v["flat"]["holds"])

    def test_the_interval_is_the_textbook_one(self):
        d = np.arange(12.0)
        m, lo, hi = AC.interval(d)
        self.assertAlmostEqual(m, 5.5)
        self.assertAlmostEqual(hi - m, 2.201 * d.std(ddof=1) / math.sqrt(12))
        with self.assertRaises(ValueError):
            AC.interval(np.array([1.0]))


if __name__ == "__main__":
    unittest.main()
