"""Printed reference layouts for measuring a wound's area, and how an area is measured through them.

Coordinates are millimetres on the skin with the wound centre at the origin, x to the right and y down (as in an image).
A layout is a tuple of rigid pieces (one per printed item, e.g. one sticker or one strip), each a tuple of square markers.
The finder delivers the four corners of each marker in the photo. If the pieces' places relative to each other are known
(one rigid layout), one homography fitted to all corners maps the skin plane to the photo (fit_homography). If every piece
is placed by hand, its position and angle on the skin are unknown and are fitted together with the homography
(fit_pieces). The wound outline is measured through the inverse homography. With markers on both sides of the wound the
scale at the wound is interpolated between them instead of extrapolated from one side.

The camera model is a pinhole camera (4000 x 3000 pixels, 69 degree horizontal field of view, the camera of
area_simulation.py) looking at a flat plane. Used by layout_simulation.py; see experiments/2026-12-14_reference_layouts.md.
"""
import math
from dataclasses import dataclass

import numpy as np

GAP_MM = 10.0            # wound edge to the nearest marker edge (Foltynski et al. 2015 placed rulers 5-10 mm away)
STRIP_SPACING_MM = 30.0  # centre to centre of the two markers on one strip
IMAGE_W, IMAGE_H = 4000, 3000
HFOV_DEG = 69.0
FOCAL_PX = (IMAGE_W / 2) / math.tan(math.radians(HFOV_DEG / 2))


@dataclass(frozen=True)
class Marker:
    """A square marker lying on the skin: its centre (mm) and the length of its side (mm)."""
    centre: tuple
    side: float

    def corners(self):
        """The four corners in mm, clockwise from the top-left, as the finder orders them."""
        cx, cy = self.centre
        h = self.side / 2
        return np.array([[cx - h, cy - h], [cx + h, cy - h], [cx + h, cy + h], [cx - h, cy + h]], dtype=np.float64)


def _beside(radius, side):
    """x of the centre of a marker whose inner edge is GAP_MM from the edge of a round wound of this radius."""
    return radius + GAP_MM + side / 2


def single(side):
    """One piece with one marker, on one side of the wound."""
    return lambda radius: ((Marker((_beside(radius, side), 0.0), side),),)


def pair(side):
    """Two pieces, one marker each, one on each side of the wound."""
    return lambda radius: tuple((Marker((s * _beside(radius, side), 0.0), side),) for s in (-1, 1))


def strips(side, spacing=STRIP_SPACING_MM):
    """Two pieces (strips), one on each side of the wound, each carrying two markers `spacing` mm apart along the strip."""
    return lambda radius: tuple(tuple(Marker((s * _beside(radius, side), dy), side) for dy in (-spacing / 2, spacing / 2))
                                for s in (-1, 1))


LAYOUTS = {
    "sticker50": single(50.0),   # the current design
    "single20": single(20.0),
    "pair12": pair(12.0),
    "strips12": strips(12.0),
}


def markers_of(pieces):
    """All markers of a layout, piece after piece."""
    return tuple(m for piece in pieces for m in piece)


def piece_corners_local(piece):
    """The corners of a piece's markers in the piece's own printed frame: relative to their centroid, as printed. This is
    all a fit knows about a piece that was placed by hand."""
    world = np.concatenate([m.corners() for m in piece])
    return world - world.mean(axis=0)


def radius_for_area(area_mm2):
    return math.sqrt(area_mm2 / math.pi)


def wound_outline(area_mm2, n=720):
    """A round wound of this area as a polygon of n points (its own area is a few parts per million smaller)."""
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    r = radius_for_area(area_mm2)
    return np.c_[r * np.cos(a), r * np.sin(a)]


def polygon_area(p):
    x, y = p[:, 0], p[:, 1]
    return 0.5 * abs(np.dot(x, np.roll(y, -1)) - np.dot(y, np.roll(x, -1)))


def apply(h, pts):
    """Map 2-D points through a 3x3 homography."""
    q = np.c_[pts, np.ones(len(pts))] @ h.T
    return q[:, :2] / q[:, 2:3]


def camera_homography(tilt_deg, direction_deg, px_per_mm):
    """Skin plane (mm) to photo pixels. The plane is tilted by tilt_deg away from facing the camera; direction_deg is the
    direction on the skin (0 = +x, 90 = +y) along which the distance to the camera changes. px_per_mm is the scale at the
    wound centre when the plane faces the camera; the wound centre is on the optical axis."""
    t, d = math.radians(tilt_deg), math.radians(direction_deg)
    turn = np.array([[math.cos(-d), -math.sin(-d), 0], [math.sin(-d), math.cos(-d), 0], [0, 0, 1]])  # tilt direction -> x
    tilt = np.array([[math.cos(t), 0, math.sin(t)], [0, 1, 0], [-math.sin(t), 0, math.cos(t)]])
    r = tilt @ turn
    k = np.array([[FOCAL_PX, 0, IMAGE_W / 2], [0, FOCAL_PX, IMAGE_H / 2], [0, 0, 1]])
    return k @ np.column_stack([r[:, 0], r[:, 1], [0, 0, FOCAL_PX / px_per_mm]])


def _normalising_transform(p):
    """Similarity that moves the points' centroid to the origin and their mean distance from it to sqrt(2)."""
    c = p.mean(axis=0)
    s = math.sqrt(2) / np.linalg.norm(p - c, axis=1).mean()
    return np.array([[s, 0, -s * c[0]], [0, s, -s * c[1]], [0, 0, 1]])


def fit_homography(points_mm, points_px):
    """Least-squares homography from the skin plane (mm) to the photo over all given marker corners: the normalised
    direct linear transform (Hartley & Zisserman, Multiple View Geometry, 2nd ed., algorithm 4.2), in float64. It is exact
    on noise-free points (OpenCV's findHomography and getPerspectiveTransform were off by up to 3e-6 in relative area here,
    from single-precision steps) and is simple enough to port to the app unchanged."""
    src, dst = np.asarray(points_mm, np.float64), np.asarray(points_px, np.float64)
    if len(src) < 4 or src.shape != dst.shape:
        raise ValueError("a homography needs at least four matching points")
    t_src, t_dst = _normalising_transform(src), _normalising_transform(dst)
    a, b = apply(t_src, src), apply(t_dst, dst)
    rows = []
    for (x, y), (u, v) in zip(a, b):
        rows.append([x, y, 1, 0, 0, 0, -u * x, -u * y, -u])
        rows.append([0, 0, 0, x, y, 1, -v * x, -v * y, -v])
    _, sv, vt = np.linalg.svd(np.array(rows))
    if sv[-2] < 1e-12 * sv[0]:
        raise ValueError("the points do not determine a homography (three or more on one line?)")
    h = np.linalg.inv(t_dst) @ vt[-1].reshape(3, 3) @ t_src
    return h / h[2, 2]


def measured_area_mm2(h_mm_to_px, outline_px):
    """Area in mm² of an outline found in the photo, measured on the skin plane through the fitted homography."""
    return polygon_area(apply(np.linalg.inv(h_mm_to_px), outline_px))


def kabsch_2d(src, dst):
    """Rotation angle and shift of the rigid motion that best maps src onto dst (least squares, no scaling)."""
    cs, cd = src.mean(axis=0), dst.mean(axis=0)
    m = (src - cs).T @ (dst - cd)
    theta = math.atan2(m[0, 1] - m[1, 0], m[0, 0] + m[1, 1])
    rot = np.array([[math.cos(theta), -math.sin(theta)], [math.sin(theta), math.cos(theta)]])
    return theta, cd - rot @ cs


# Parameters of fit_pieces: the homography from the first piece's frame to the photo with h[2,2] = 1 (8 numbers), then the
# rotation and shift (theta, tx, ty) of every further piece in the first piece's frame.

def _plane_points(params, locals_):
    """Every corner in the first piece's frame, and for each corner which piece it belongs to (-1 for the first)."""
    pts, owner = [locals_[0]], [np.full(len(locals_[0]), -1)]
    for k, loc in enumerate(locals_[1:]):
        th, tx, ty = params[8 + 3 * k: 11 + 3 * k]
        c, s = math.cos(th), math.sin(th)
        pts.append(loc @ np.array([[c, s], [-s, c]]) + (tx, ty))
        owner.append(np.full(len(loc), k))
    return np.concatenate(pts), np.concatenate(owner)


def _predict(params, locals_):
    """Predicted photo positions of every corner, piece after piece (N x 2)."""
    q, _ = _plane_points(params, locals_)
    h = params[:8]
    w = h[6] * q[:, 0] + h[7] * q[:, 1] + 1.0
    return np.c_[(h[0] * q[:, 0] + h[1] * q[:, 1] + h[2]) / w, (h[3] * q[:, 0] + h[4] * q[:, 1] + h[5]) / w]


def _jacobian(params, locals_):
    """Derivatives of _predict(...).ravel() (u0, v0, u1, v1, ...) with respect to the parameters, worked out by hand."""
    q, owner = _plane_points(params, locals_)
    h = params[:8]
    x, y = q[:, 0], q[:, 1]
    w = h[6] * x + h[7] * y + 1.0
    u = (h[0] * x + h[1] * y + h[2]) / w
    v = (h[3] * x + h[4] * y + h[5]) / w
    n = len(q)
    jac = np.zeros((2 * n, len(params)))
    ju, jv = jac[0::2], jac[1::2]
    ju[:, 0], ju[:, 1], ju[:, 2] = x / w, y / w, 1 / w
    jv[:, 3], jv[:, 4], jv[:, 5] = x / w, y / w, 1 / w
    ju[:, 6], ju[:, 7] = -u * x / w, -u * y / w
    jv[:, 6], jv[:, 7] = -v * x / w, -v * y / w
    du_dx, du_dy = (h[0] - u * h[6]) / w, (h[1] - u * h[7]) / w   # how a corner's photo position moves with its plane position
    dv_dx, dv_dy = (h[3] - v * h[6]) / w, (h[4] - v * h[7]) / w
    for k, loc in enumerate(locals_[1:]):
        rows = owner == k
        th = params[8 + 3 * k]
        c, s = math.cos(th), math.sin(th)
        dx_dth = -s * loc[:, 0] - c * loc[:, 1]
        dy_dth = c * loc[:, 0] - s * loc[:, 1]
        col = 8 + 3 * k
        ju[rows, col] = du_dx[rows] * dx_dth + du_dy[rows] * dy_dth
        jv[rows, col] = dv_dx[rows] * dx_dth + dv_dy[rows] * dy_dth
        ju[rows, col + 1], ju[rows, col + 2] = du_dx[rows], du_dy[rows]
        jv[rows, col + 1], jv[rows, col + 2] = dv_dx[rows], dv_dy[rows]
    return jac


@dataclass(frozen=True)
class PieceFit:
    h: np.ndarray       # first piece's frame (mm) -> photo (px), h[2,2] = 1
    poses: tuple        # (theta, tx, ty) of every further piece in the first piece's frame
    converged: bool
    rms_px: float       # root mean square distance between found and predicted corners
    iterations: int


def fit_pieces(locals_, observed, max_iter=200):
    """Fit the plane-to-photo homography and the placement of every hand-placed piece from the corners found in the photo.

    locals_: each piece's corners in its own printed frame (piece_corners_local); observed: the same corners as found in the
    photo, in the same order. Minimises the summed squared distance between found and predicted corners (the maximum-
    likelihood fit for Gaussian corner noise) by Levenberg-Marquardt, started from the normalised DLT of the first piece and
    a rigid alignment of the others. The fit runs in normalised coordinates (an isotropic scaling of millimetres and of
    pixels, which keeps the criterion the same up to a constant) so that its equations stay well conditioned."""
    if len(locals_) != len(observed) or not locals_:
        raise ValueError("give the corners of every piece, in the printed frame and in the photo")
    if any(np.shape(a) != np.shape(b) for a, b in zip(locals_, observed)) or len(locals_[0]) < 4:
        raise ValueError("every piece needs the same corners in both lists, and the first piece at least four")
    h0 = fit_homography(locals_[0], observed[0])
    poses0 = [kabsch_2d(loc, apply(np.linalg.inv(h0), obs)) for loc, obs in zip(locals_[1:], observed[1:])]

    # normalise: millimetres in the first piece's frame and pixels, each by an isotropic similarity
    plane = np.concatenate([locals_[0]] + [loc @ np.array([[math.cos(t), math.sin(t)], [-math.sin(t), math.cos(t)]]) + sh
                                           for loc, (t, sh) in zip(locals_[1:], poses0)])
    t_mm, t_px = _normalising_transform(plane), _normalising_transform(np.concatenate(observed))
    c, m = t_mm[0, 0], -t_mm[:2, 2] / t_mm[0, 0]
    locals_n = [c * (locals_[0] - m)] + [c * loc for loc in locals_[1:]]
    obs_n = apply(t_px, np.concatenate(observed)).ravel()
    hn = t_px @ h0 @ np.linalg.inv(t_mm)
    params = np.r_[(hn / hn[2, 2]).ravel()[:8], [v for t, sh in poses0 for v in (t, *(c * (sh - m)))]]

    def cost(p):
        r = _predict(p, locals_n).ravel() - obs_n
        return r, float(r @ r)

    res, f = cost(params)
    lam, converged, it = None, False, 0
    for it in range(1, max_iter + 1):
        jac = _jacobian(params, locals_n)
        a, g = jac.T @ jac, jac.T @ res
        diag = np.diag(a).copy()
        lam = 1e-3 * diag.max() if lam is None else lam
        while True:
            step = np.linalg.solve(a + lam * np.diag(diag), -g)
            trial = params + step
            res_t, f_t = cost(trial)
            if f_t < f:
                break
            lam *= 10.0
            if lam > 1e20:
                break
        small_step = np.max(np.abs(step)) <= 1e-14 * (1.0 + np.max(np.abs(params)))
        if f_t < f:
            done = (f - f_t) <= 1e-15 * f or small_step
            params, res, f = trial, res_t, f_t
            lam = max(lam / 10.0, 1e-15)
            if done:
                converged = True
                break
        elif small_step or f == 0.0:
            converged = True     # no step lowers the cost any more: at the minimum
            break
        else:
            break                # the damping ran away without finding a lower cost
    hn_fit = np.r_[params[:8], 1.0].reshape(3, 3)
    h = np.linalg.inv(t_px) @ hn_fit @ t_mm
    poses = tuple((float(params[8 + 3 * k]), *(params[9 + 3 * k: 11 + 3 * k] / c + m)) for k in range(len(locals_) - 1))
    rms = math.sqrt(f / (len(obs_n) / 2)) / t_px[0, 0]   # root mean square distance per corner, back in pixels
    return PieceFit(h=h / h[2, 2], poses=poses, converged=converged, rms_px=rms, iterations=it)
