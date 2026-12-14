import unittest

import numpy as np

import common  # noqa: F401
import reference_layouts as RL
import render_plane as RP
import sticker_finder as STK
import strip_finder as SF

LIGHT_SKIN, DARK_SKIN = RP.SKINS["light"], RP.SKINS["dark"]


def beside(angle_left=6.0, angle_right=-4.0):
    """Two strips placed by hand: near marker edge 7 mm from the wound edge, slightly turned."""
    x = RL.radius_for_area(400.0) + 7.0 + SF.SIDE_MM / 2
    return [((RP.CENTRE[0] - x, RP.CENTRE[1] + 3.0), angle_left), ((RP.CENTRE[0] + x, RP.CENTRE[1] - 2.0), angle_right)]


def render(strips, skin, tilt_deg=0.0, direction_deg=0.0, extra_dark_square=False, seed=0):
    """Photo, wound mask, true wound area (mm2) and true marker corners (px) of strips placed on skin."""
    scene = RP.Scene()
    for k, (centre, angle) in enumerate(strips):
        RP.add_strip(scene, centre, angle, grey=k == 0)
    if extra_dark_square:
        scene.fill([[20, 115], [32, 115], [32, 127], [20, 127]], RP.BLACK)          # solid, no white inside: not a marker
    p = RP.render(scene, skin, tilt_deg=tilt_deg, direction_deg=direction_deg, seed=seed)
    return p.rgb, p.wound_mask, p.wound_area_mm2, p.marker_quads_px


class GeometryTest(unittest.TestCase):
    def test_the_canonical_order_does_not_depend_on_where_each_marker_list_starts(self):
        qa = np.array([[0, 0], [10, 0], [10, 10], [0, 10]], float)
        qb = qa + (0, 30)
        ref = SF.canonical_corners(qa, qb)
        for ka in range(4):
            for kb in range(4):
                self.assertTrue(np.allclose(SF.canonical_corners(np.roll(qa, ka, 0), np.roll(qb, kb, 0)), ref))

    def test_the_printed_strip_in_canonical_order_is_centred_and_has_the_printed_spacing(self):
        loc = SF.strip_local_corners()
        self.assertEqual(loc.shape, (8, 2))
        self.assertTrue(np.allclose(loc.mean(axis=0), 0.0))
        self.assertAlmostEqual(np.linalg.norm(loc[:4].mean(axis=0) - loc[4:].mean(axis=0)), SF.SPEC["spacing_mm"])

    def test_swapping_the_two_markers_gives_the_same_shape_turned_half_a_turn(self):
        loc = SF.strip_local_corners()
        qa, qb = loc[:4], loc[4:]
        swapped = SF.canonical_corners(qb, qa)
        self.assertTrue(np.allclose(swapped, -SF.canonical_corners(qa, qb)))   # the strip is symmetric under 180 degrees


class FinderTest(unittest.TestCase):
    def check(self, skin, tilt, direction=0.0):
        photo, mask, truth, corners = render(beside(), skin, tilt, direction)
        markers = SF.find_markers(photo)
        self.assertEqual(len(markers), 4)
        for true in corners:                                      # every true marker found, corners within a pixel
            got = min(markers, key=lambda m: np.linalg.norm(m.corners.mean(axis=0) - true.mean(axis=0)))
            err = min(np.linalg.norm(np.roll(got.corners, k, 0) - true, axis=1).max() for k in range(4))
            self.assertLess(err, 1.0)
        strips = SF.pair_strips(markers)
        self.assertEqual(len(strips), 2)
        fit = SF.fit_strips(strips)
        self.assertTrue(fit.converged)
        self.assertLess(abs(SF.area_mm2(mask, fit) / truth - 1), 0.01)

    def test_light_skin_flat(self):
        self.check(LIGHT_SKIN, 0.0)

    def test_dark_skin_tilted_30_degrees(self):
        self.check(DARK_SKIN, 30.0, 70.0)

    def test_nothing_is_found_without_strips_and_a_solid_dark_square_is_not_a_marker(self):
        photo, _, _, _ = render([], LIGHT_SKIN, extra_dark_square=True)
        self.assertEqual(SF.find_markers(photo), [])

    def test_one_strip_is_paired_on_its_own(self):
        photo, _, _, _ = render(beside()[:1], LIGHT_SKIN, 10.0)
        self.assertEqual(len(SF.pair_strips(SF.find_markers(photo))), 1)

    def test_the_renderer_is_fair_to_the_50_mm_sticker_too(self):
        # verify_references_rendered.py compares the two references in these photos, so the sticker's own finder must
        # locate its sticker in them as well as the strip finder locates the strips
        x = RL.radius_for_area(400.0) + 7.0 + 25.0
        scene = RP.Scene()
        RP.add_sticker(scene, (RP.CENTRE[0] + x, RP.CENTRE[1]), 8.0)
        p = RP.render(scene, DARK_SKIN, tilt_deg=20.0, direction_deg=30.0)
        found = STK.find_stickers(p.rgb)
        self.assertEqual(len(found), 1)
        true = p.marker_quads_px[0]
        err = min(np.linalg.norm(np.roll(found[0].corners, k, 0) - true, axis=1).max() for k in range(4))
        self.assertLess(err, 1.0)
        self.assertLess(abs(STK.area_mm2(p.wound_mask, found[0]) / p.wound_area_mm2 - 1), 0.02)

    def test_a_stray_marker_beside_the_strips_does_not_change_the_pairing(self):
        # the wider hole-share band can let more hollow squares through; the pairing geometry (a partner exactly 30 mm along
        # an edge axis) is what keeps a stray one out of the strips
        photo, mask, truth, _ = render(beside(), LIGHT_SKIN, 20.0, 50.0)
        scene = RP.Scene()
        for k, (centre, angle) in enumerate(beside()):
            RP.add_strip(scene, centre, angle, grey=k == 0)
        x0, y0 = RP.CENTRE[0] - 45.0, RP.CENTRE[1] + 30.0                         # 12 mm hollow square, 20 mm off a strip
        scene.fill([[x0, y0], [x0 + 12, y0], [x0 + 12, y0 + 12], [x0, y0 + 12]], RP.BLACK)
        scene.fill([[x0 + 1.2, y0 + 1.2], [x0 + 10.8, y0 + 1.2], [x0 + 10.8, y0 + 10.8], [x0 + 1.2, y0 + 10.8]], RP.WHITE)
        p = RP.render(scene, LIGHT_SKIN, tilt_deg=20.0, direction_deg=50.0)
        markers = SF.find_markers(p.rgb)
        self.assertEqual(len(markers), 5)
        strips = SF.pair_strips(markers)
        self.assertEqual(len(strips), 2)
        self.assertLess(abs(SF.area_mm2(p.wound_mask, SF.fit_strips(strips)) / p.wound_area_mm2 - 1), 0.01)

    def test_the_hole_share_band_for_small_markers_keeps_the_sticker_lower_limit(self):
        self.assertEqual(SF.HOLE_SHARE[0], 0.5)            # false shapes in 60 real photos without a sticker: at most 0.39
        self.assertGreater(SF.HOLE_SHARE[1], 0.863)          # the largest share of a true marker in the development photos

    def test_measuring_needs_at_least_one_strip(self):
        with self.assertRaises(ValueError):
            SF.fit_strips([])


if __name__ == "__main__":
    unittest.main()
