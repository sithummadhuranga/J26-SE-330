import unittest

import numpy as np

import common  # noqa: F401
import verify_references_rendered as V


class PlacementTest(unittest.TestCase):
    def test_every_reference_lies_exactly_at_the_drawn_gap_however_it_is_turned(self):
        rng = np.random.default_rng(3)
        for _ in range(20):
            st = V.draw_settings(rng)
            strips = V.strips_scene(st)
            for k in range(2):                                    # each strip on its own
                self.assertAlmostEqual(V.clearance_mm(strips.marker_quads[2 * k:2 * k + 2]), st["gap"], places=5)
            self.assertAlmostEqual(V.clearance_mm(V.sticker_scene(st).marker_quads), st["gap"], places=5)

    def test_the_same_seed_gives_the_same_settings(self):
        a = V.draw_settings(np.random.default_rng([0, 1, 2]))
        b = V.draw_settings(np.random.default_rng([0, 1, 2]))
        self.assertEqual(a, b)


class DecisionTest(unittest.TestCase):
    def row(self, skin, tilt, strips_ok, strips_err, sticker_err):
        return dict(skin=skin, tilt=tilt, strips=dict(detected=strips_ok, area_err=strips_err),
                    sticker=dict(detected=True, area_err=sticker_err))

    def test_both_rules_must_hold(self):
        good = [self.row(s, t, True, 0.5, 1.0) for s in ("light", "dark") for t in (0.0, 40.0) for _ in range(20)]
        self.assertTrue(V.decide(good)["print_strips"])
        missed = [dict(r, strips=dict(detected=False, area_err=None)) if r["skin"] == "dark" and i % 10 == 0 else r
                  for i, r in enumerate(good)]                                   # dark skin detected in 90% only
        d = V.decide(missed)
        self.assertFalse(d["rule1_detection"])
        self.assertFalse(d["print_strips"])
        worse = [self.row(r["skin"], r["tilt"], True, 2.0 if r["tilt"] == 40.0 else 0.5, 1.0) for r in good]
        d = V.decide(worse)
        self.assertTrue(d["rule1_detection"])
        self.assertFalse(d["rule2_accuracy"])


class RunTest(unittest.TestCase):
    def test_one_photo_pair_is_measured_with_both_references(self):
        rows = V.run(1, 0, skins=("dark",), tilts=(20.0,), log=lambda *a: None)
        r = rows[0]
        self.assertTrue(r["strips"]["detected"])
        self.assertTrue(r["sticker"]["detected"])
        self.assertLess(abs(r["strips"]["area_err"]), 2.0)
        self.assertLess(abs(r["sticker"]["area_err"]), 5.0)
        self.assertEqual(len(r["strips"]["corner_err"]), 4)

    def test_the_number_of_processes_does_not_change_any_number(self):
        kw = dict(skins=("light", "dark"), tilts=(30.0,), log=lambda *a: None)
        self.assertEqual(V.run(1, 5, workers=1, **kw), V.run(1, 5, workers=2, **kw))


if __name__ == "__main__":
    unittest.main()
