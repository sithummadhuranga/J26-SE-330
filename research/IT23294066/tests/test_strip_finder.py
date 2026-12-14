import math
import unittest

import cv2
import numpy as np

import common  # noqa: F401
import reference_layouts as RL
from area_simulation import lin_srgb, srgb_lin
import strip_finder as SF

PLANE_PPM = 20.0                       # drawing resolution of the skin plane (px per mm)
PLANE_MM = (160.0, 120.0)
CENTRE = (80.0, 60.0)
LIGHT_SKIN, DARK_SKIN = (205, 160, 135), (75, 55, 48)   # the darker one is the colour component's skin_b stand-in


def rot(a):
    return np.array([[math.cos(a), -math.sin(a)], [math.sin(a), math.cos(a)]])


def strip_world(centre_mm, angle_deg):
    """Printed strip geometry (outline, marker quads, grey patch) placed on the plane at a centre and an angle (mm)."""
    w, h = SF.SPEC["strip_mm"]
    r, c = rot(math.radians(angle_deg)), np.array(centre_mm)
    place = lambda p: (np.asarray(p, float) - (w / 2, h / 2)) @ r.T + c
    outline = place([[0, 0], [w, 0], [w, h], [0, h]])
    s, f = SF.SIDE_MM, SF.FRAME_MM
    markers = []
    for mx, my in SF.SPEC["marker_centres_mm"]:
        outer = [[mx - s / 2, my - s / 2], [mx + s / 2, my - s / 2], [mx + s / 2, my + s / 2], [mx - s / 2, my + s / 2]]
        inner = [[mx - s / 2 + f, my - s / 2 + f], [mx + s / 2 - f, my - s / 2 + f], [mx + s / 2 - f, my + s / 2 - f],
                 [mx - s / 2 + f, my + s / 2 - f]]
        markers.append((place(outer), place(inner)))
    return outline, markers


def render(strips, skin, tilt_deg=0.0, direction_deg=0.0, extra_dark_square=False, seed=0):
    """Photo (4000 x 3000 RGB), the wound mask in the photo, the true wound area (mm2) and the true marker corners (px)."""
    canvas = np.zeros((int(PLANE_MM[1] * PLANE_PPM), int(PLANE_MM[0] * PLANE_PPM), 3), np.uint8)
    canvas[:] = skin
    fill = lambda poly, colour: cv2.fillPoly(canvas, [np.round(np.asarray(poly) * PLANE_PPM * 16).astype(np.int32)], colour,
                                             lineType=cv2.LINE_AA, shift=4)
    a = np.linspace(0, 2 * math.pi, 720, endpoint=False)
    rad = RL.radius_for_area(400.0)
    wound = np.c_[CENTRE[0] + rad * np.cos(a), CENTRE[1] + rad * np.sin(a)]
    fill(wound, (150, 30, 40))
    true_corners = []
    for centre, angle in strips:
        outline, markers = strip_world(centre, angle)
        fill(outline, (245, 245, 245))
        for outer, inner in markers:
            fill(outer, (10, 10, 10))
            fill(inner, (245, 245, 245))
            true_corners.append(outer)
    if extra_dark_square:
        fill([[20, 95], [32, 95], [32, 107], [20, 107]], (10, 10, 10))          # solid, no white inside: not a marker
    to_canvas = np.array([[PLANE_PPM, 0, 0], [0, PLANE_PPM, 0], [0, 0, 1]])
    cam = RL.camera_homography(tilt_deg, direction_deg, 10.0) @ np.array([[1, 0, -CENTRE[0]], [0, 1, -CENTRE[1]], [0, 0, 1]])
    # A lens mixes light, not display values: blur and resample in linear light (as area_simulation.render), then encode.
    lin = srgb_lin(canvas.astype(np.float32) / 255.0).astype(np.float32)
    lin = cv2.GaussianBlur(lin, (0, 0), 0.5 * PLANE_PPM / 10.0)                           # no aliasing when shrinking
    bg = tuple(float(v) for v in srgb_lin(np.array(skin, np.float32) / 255.0))
    lin = cv2.warpPerspective(lin, cam @ np.linalg.inv(to_canvas), (RL.IMAGE_W, RL.IMAGE_H), flags=cv2.INTER_LINEAR,
                              borderMode=cv2.BORDER_CONSTANT, borderValue=bg)
    lin = cv2.GaussianBlur(lin, (0, 0), 0.8)
    photo = lin_srgb(np.clip(lin, 0, 1)) * 255.0
    photo = np.clip(photo + np.random.default_rng(seed).normal(0, 2.0, photo.shape), 0, 255).astype(np.uint8)
    wound_mask = np.zeros((RL.IMAGE_H, RL.IMAGE_W), np.uint8)
    cv2.fillPoly(wound_mask, [np.round(RL.apply(cam, wound) * 16).astype(np.int32)], 1, shift=4)
    return photo, wound_mask.astype(bool), RL.polygon_area(wound), [RL.apply(cam, c) for c in true_corners]


def beside(angle_left=6.0, angle_right=-4.0):
    """Two strips placed by hand: near marker edge 7 mm from the wound edge, slightly turned."""
    x = RL.radius_for_area(400.0) + 7.0 + SF.SIDE_MM / 2
    return [((CENTRE[0] - x, CENTRE[1] + 3.0), angle_left), ((CENTRE[0] + x, CENTRE[1] - 2.0), angle_right)]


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

    def test_measuring_needs_at_least_one_strip(self):
        with self.assertRaises(ValueError):
            SF.fit_strips([])


if __name__ == "__main__":
    unittest.main()
