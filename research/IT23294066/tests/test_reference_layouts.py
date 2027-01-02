import json
import math
import os
import tempfile
import unittest

import numpy as np

import common  # noqa: F401
import layout_simulation as LS
import reference_layouts as RL


class MarkerTest(unittest.TestCase):
    def test_corners_are_a_square_of_the_given_side_around_the_centre_clockwise_from_top_left(self):
        c = RL.Marker(centre=(10.0, -5.0), side=12.0).corners()
        self.assertTrue(np.allclose(c, [[4, -11], [16, -11], [16, 1], [4, 1]]))
        self.assertAlmostEqual(RL.polygon_area(c), 144.0)


class LayoutTest(unittest.TestCase):
    R = 11.28  # radius of a 400 mm² wound

    def inner_gap(self, m):
        """Distance from the wound edge to the nearest edge of a marker lying beside it on the x axis."""
        return abs(m.centre[0]) - m.side / 2 - self.R

    def test_every_layout_keeps_its_markers_off_the_wound_at_the_chosen_gap(self):
        for name, make in RL.LAYOUTS.items():
            for m in RL.markers_of(make(self.R)):
                self.assertAlmostEqual(self.inner_gap(m), RL.GAP_MM, places=9, msg=name)

    def test_single_markers_sit_on_one_side_and_the_two_sided_layouts_on_both(self):
        self.assertEqual([m.side for m in RL.markers_of(RL.LAYOUTS["sticker50"](self.R))], [50.0])
        self.assertEqual([m.side for m in RL.markers_of(RL.LAYOUTS["single20"](self.R))], [20.0])
        pair = RL.markers_of(RL.LAYOUTS["pair12"](self.R))
        self.assertEqual(sorted(np.sign([m.centre[0] for m in pair])), [-1, 1])
        strips = RL.markers_of(RL.LAYOUTS["strips12"](self.R))
        self.assertEqual(len(strips), 4)
        for side in (-1, 1):
            ys = sorted(m.centre[1] for m in strips if np.sign(m.centre[0]) == side)
            self.assertAlmostEqual(ys[1] - ys[0], RL.STRIP_SPACING_MM)


class PieceTest(unittest.TestCase):
    R = 11.28

    def test_a_layout_is_made_of_rigid_pieces_one_per_printed_item(self):
        self.assertEqual([len(p) for p in RL.LAYOUTS["sticker50"](self.R)], [1])
        self.assertEqual([len(p) for p in RL.LAYOUTS["pair12"](self.R)], [1, 1])
        self.assertEqual([len(p) for p in RL.LAYOUTS["strips12"](self.R)], [2, 2])
        for piece in RL.LAYOUTS["strips12"](self.R):                    # a strip is the two markers on one side
            self.assertEqual(len({np.sign(m.centre[0]) for m in piece}), 1)

    def test_a_piece_in_its_own_frame_is_centred_and_keeps_its_printed_shape(self):
        piece = RL.LAYOUTS["strips12"](self.R)[1]
        local = RL.piece_corners_local(piece)
        world = np.concatenate([m.corners() for m in piece])
        self.assertTrue(np.allclose(local.mean(axis=0), 0.0))
        self.assertTrue(np.allclose(local, world - world.mean(axis=0)))

    def test_kabsch_recovers_a_known_rotation_and_shift(self):
        src = np.random.default_rng(2).uniform(-20, 20, (8, 2))
        th, t = 0.7, np.array([31.0, -12.0])
        rot = np.array([[np.cos(th), -np.sin(th)], [np.sin(th), np.cos(th)]])
        got_th, got_t = RL.kabsch_2d(src, src @ rot.T + t)
        self.assertAlmostEqual(got_th, th, places=12)
        self.assertTrue(np.allclose(got_t, t, atol=1e-12))

    def test_the_jacobian_matches_finite_differences(self):
        rng = np.random.default_rng(3)
        locals_ = [rng.uniform(-15, 15, (8, 2)), rng.uniform(-15, 15, (8, 2))]
        h = RL.camera_homography(25.0, 40.0, 10.0)
        params = np.r_[(h / h[2, 2]).ravel()[:8], 0.3, 40.0, -5.0]
        jac = RL._jacobian(params, locals_)
        num = np.zeros_like(jac)
        for k in range(len(params)):
            step = 1e-6 * max(1.0, abs(params[k]))
            up, down = params.copy(), params.copy()
            up[k] += step
            down[k] -= step
            num[:, k] = (RL._predict(up, locals_) - RL._predict(down, locals_)).ravel() / (2 * step)
        self.assertTrue(np.allclose(jac, num, rtol=1e-5, atol=1e-6))

    def test_free_fit_without_noise_recovers_the_area_whatever_the_true_placement(self):
        outline = RL.wound_outline(400.0)
        for name in ("pair12", "strips12", "sticker50"):
            pieces = RL.LAYOUTS[name](RL.radius_for_area(400.0))
            h = RL.camera_homography(40.0, 123.0, 10.0)
            observed = [RL.apply(h, np.concatenate([m.corners() for m in p])) for p in pieces]
            fit = RL.fit_pieces([RL.piece_corners_local(p) for p in pieces], observed)
            self.assertTrue(fit.converged, name)
            got = RL.measured_area_mm2(fit.h, RL.apply(h, outline))
            self.assertAlmostEqual(got / RL.polygon_area(outline), 1.0, places=9, msg=name)

    def test_the_free_fit_never_reprojects_worse_than_the_dlt_it_starts_from(self):
        rng = np.random.default_rng(4)
        pieces = RL.LAYOUTS["strips12"](RL.radius_for_area(400.0))
        h = RL.camera_homography(30.0, 10.0, 10.0)
        world = np.concatenate([m.corners() for p in pieces for m in p])
        found = RL.apply(h, world) + rng.normal(0, 1.3, world.shape)
        dlt = RL.fit_homography(world, found)
        rms_dlt = np.sqrt(np.mean(np.sum((RL.apply(dlt, world) - found) ** 2, axis=1)))
        fit = RL.fit_pieces([world], [found])                      # one rigid piece: same model as the DLT
        self.assertLessEqual(fit.rms_px, rms_dlt + 1e-12)


class CameraTest(unittest.TestCase):
    def test_a_flat_view_maps_the_wound_centre_to_the_image_centre_with_the_asked_scale(self):
        H = RL.camera_homography(0.0, 0.0, 10.0)
        p = RL.apply(H, np.array([[0.0, 0.0], [1.0, 0.0], [0.0, 1.0]]))
        self.assertTrue(np.allclose(p[0], [RL.IMAGE_W / 2, RL.IMAGE_H / 2]))
        self.assertAlmostEqual(np.linalg.norm(p[1] - p[0]), 10.0, places=9)
        self.assertAlmostEqual(np.linalg.norm(p[2] - p[0]), 10.0, places=9)

    def test_tilt_makes_the_scale_change_along_the_tilt_direction_only(self):
        def scale_at(H, x, y):
            p = RL.apply(H, np.array([[x, y], [x + 0.01, y]]))
            return np.linalg.norm(p[1] - p[0]) / 0.01
        H = RL.camera_homography(30.0, 0.0, 10.0)
        self.assertGreater(abs(scale_at(H, 40, 0) - scale_at(H, -40, 0)), 0.5)
        self.assertAlmostEqual(scale_at(H, 0, 40), scale_at(H, 0, -40), places=6)
        H90 = RL.camera_homography(30.0, 90.0, 10.0)
        self.assertAlmostEqual(scale_at(H90, 40, 0), scale_at(H90, -40, 0), places=6)


class AreaTest(unittest.TestCase):
    def test_the_outline_has_the_asked_area(self):
        self.assertAlmostEqual(RL.polygon_area(RL.wound_outline(400.0)), 400.0, delta=0.04)

    def test_without_corner_noise_every_layout_measures_the_area_exactly_even_at_40_degrees(self):
        outline = RL.wound_outline(400.0)
        for name, make in RL.LAYOUTS.items():
            markers = RL.markers_of(make(RL.radius_for_area(400.0)))
            H = RL.camera_homography(40.0, 33.0, 10.0)
            corners_mm = np.concatenate([m.corners() for m in markers])
            fit = RL.fit_homography(corners_mm, RL.apply(H, corners_mm))
            got = RL.measured_area_mm2(fit, RL.apply(H, outline))
            self.assertAlmostEqual(got / RL.polygon_area(outline), 1.0, places=10, msg=name)

    def test_fewer_than_four_points_or_points_on_one_line_are_refused(self):
        with self.assertRaises(ValueError):
            RL.fit_homography(np.zeros((3, 2)), np.zeros((3, 2)))
        line = np.array([[0, 0], [1, 0], [2, 0], [3, 0]], float)
        with self.assertRaises(ValueError):
            RL.fit_homography(line, line * 2)

    def test_a_least_squares_fit_over_many_points_recovers_a_known_homography(self):
        h = RL.camera_homography(25.0, 70.0, 9.0)
        pts = np.random.default_rng(1).uniform(-40, 40, (16, 2))
        fit = RL.fit_homography(pts, RL.apply(h, pts))
        self.assertTrue(np.allclose(fit, h / h[2, 2], rtol=1e-9, atol=1e-9))


class SimulationTest(unittest.TestCase):
    def test_corner_noise_scale_is_the_same_for_every_marker_unless_the_pessimistic_variant_is_asked(self):
        self.assertEqual(LS.corner_sigma(12.0, 1.3, scaled=False), 1.3)
        self.assertAlmostEqual(LS.corner_sigma(12.0, 1.3, scaled=True), 1.3 * math.sqrt(50 / 12))
        self.assertAlmostEqual(LS.corner_sigma(50.0, 1.3, scaled=True), 1.3)

    def test_no_noise_gives_no_error_and_the_same_seed_gives_the_same_numbers(self):
        rng = np.random.default_rng(0)
        errs = LS.errors_pct("strips12", 400.0, 20.0, sigma=0.0, scaled=False, trials=20, rng=rng)
        self.assertLess(np.abs(errs).max(), 1e-8)   # percent
        a = LS.errors_pct("pair12", 400.0, 20.0, 1.3, False, 50, np.random.default_rng(5))
        b = LS.errors_pct("pair12", 400.0, 20.0, 1.3, False, 50, np.random.default_rng(5))
        self.assertTrue(np.array_equal(a, b))

    def test_the_decision_follows_the_written_rule(self):
        def cell(p95):
            return {"p95_abs": p95}
        ok = {t: {"strips12": cell(1.0), "sticker50": cell(1.0)} for t in LS.TILTS}
        self.assertTrue(LS.strips_go_forward(ok))
        bad = {t: dict(v) for t, v in ok.items()}
        bad[30.0] = {"strips12": cell(1.01), "sticker50": cell(1.0)}
        self.assertFalse(LS.strips_go_forward(bad))

    def test_main_writes_every_setting_and_the_decision(self):
        out = os.path.join(tempfile.mkdtemp(), "r.json")
        LS.main(["--out", out, "--trials", "30"])
        r = json.load(open(out))
        self.assertIn("decision", r)
        self.assertEqual(r["config"]["trials"], 30)
        keys = {(c["area_mm2"], c["sigma_px"], c["scaled"], c["tilt_deg"], c["layout"]) for c in r["cells"]}
        self.assertEqual(len(keys), len(LS.AREAS) * len(LS.SIGMAS) * 2 * len(LS.TILTS) * len(RL.LAYOUTS))


if __name__ == "__main__":
    unittest.main()
