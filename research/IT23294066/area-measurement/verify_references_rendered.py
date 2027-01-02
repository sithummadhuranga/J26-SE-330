"""The real finders on rendered photos: the two strips (strip_finder.py) against the 50 mm sticker (sticker_finder.py).

Plans and decision rule: experiments/2026-12-15_rendered_references.md, _3b.md and 2026-12-20_rendered_references_3c.md,
each written before its run. Every photo pair
shares its photo settings (paired comparison); only the reference on the skin differs.

    python verify_references_rendered.py --out results.json [--per-cell 20] [--seed 0] [--workers 1]
"""
import argparse
import json
import math
import sys
from concurrent.futures import ProcessPoolExecutor
from contextlib import nullcontext
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import reference_layouts as RL  # noqa: E402
import render_plane as RP  # noqa: E402
import sticker_finder as STK  # noqa: E402
import strip_finder as SF  # noqa: E402

TILTS = (0.0, 10.0, 20.0, 30.0, 40.0)
SKINS = tuple(RP.SKINS)            # light, medium, dark
WOUND_MM2 = 400.0
STICKER_SIDE = float(RP.STICKER["side_mm"])
DETECT_SHARE = 0.95


def draw_settings(rng):
    """Every random setting of one photo pair, in a fixed order."""
    return dict(direction=rng.uniform(0, 360), px_per_mm=rng.uniform(8, 12), gain=math.exp(rng.uniform(math.log(0.6), math.log(1.5))),
                wb=(rng.uniform(0.9, 1.1), 1.0, rng.uniform(0.9, 1.1)), blur=rng.uniform(0.6, 1.4), noise=rng.uniform(1, 4),
                gap=rng.uniform(5, 10), strip_angles=(rng.uniform(-15, 15), rng.uniform(-15, 15)),
                strip_shifts=(rng.uniform(-5, 5), rng.uniform(-5, 5)), sticker_angle=rng.uniform(-15, 15),
                sticker_side=1 if rng.uniform() < 0.5 else -1, noise_seed=int(rng.integers(0, 2**31)))


def _segment_distance(p, a, b):
    t = np.clip(np.dot(p - a, b - a) / np.dot(b - a, b - a), 0.0, 1.0)
    return float(np.linalg.norm(p - (a + t * (b - a))))


def clearance_mm(quads):
    """Distance from the wound edge to the nearest marker edge (mm)."""
    c = np.asarray(RP.CENTRE, float)
    return min(_segment_distance(c, q[i], q[(i + 1) % 4]) for q in quads for i in range(4)) - RL.radius_for_area(WOUND_MM2)


def _at_gap(add, sgn, gap, x0):
    """Centre x at which the reference that add(scene, x) draws is exactly `gap` mm from the wound edge, moving it along x.
    A turned reference swings its markers sideways, so the centre is found by iteration, not by a formula."""
    x = x0
    for _ in range(50):
        scene = RP.Scene()
        add(scene, x)
        err = gap - clearance_mm(scene.marker_quads)
        if abs(err) < 1e-6:
            return x
        x += sgn * err
    raise RuntimeError("could not place the reference at the asked gap")


def strips_scene(st):
    scene = RP.Scene()
    x0 = RL.radius_for_area(WOUND_MM2) + st["gap"] + SF.SIDE_MM / 2
    for k, sgn in enumerate((-1, 1)):
        ang, shift = st["strip_angles"][k], st["strip_shifts"][k]
        a = math.radians(ang)
        cy = RP.CENTRE[1] + shift * math.cos(a)
        add = lambda sc, x, ang=ang, cy=cy, k=k: RP.add_strip(sc, (x, cy), ang, grey=k == 0)
        add(scene, _at_gap(add, sgn, st["gap"], RP.CENTRE[0] + sgn * x0 - shift * math.sin(a)))
    return scene


def sticker_scene(st):
    scene = RP.Scene()
    sgn = st["sticker_side"]
    add = lambda sc, x: RP.add_sticker(sc, (x, RP.CENTRE[1]), st["sticker_angle"])
    add(scene, _at_gap(add, sgn, st["gap"], RP.CENTRE[0] + sgn * (RL.radius_for_area(WOUND_MM2) + st["gap"] + STICKER_SIDE / 2)))
    return scene


def _corner_error(found, true):
    return float(min(np.linalg.norm(np.roll(found, k, axis=0) - true, axis=1).max() for k in range(4)))


def photo(scene, skin, tilt, st):
    return RP.render(scene, RP.SKINS[skin], WOUND_MM2, tilt, st["direction"], st["px_per_mm"], st["gain"], st["wb"],
                     st["blur"], st["noise"], jpeg_quality=90, seed=st["noise_seed"])


def measure_strips(p):
    markers = SF.find_markers(p.rgb)
    strips = SF.pair_strips(markers)
    out = dict(markers=len(markers), strips=len(strips), detected=False, area_err=None, corner_err=[])
    for true in p.marker_quads_px:
        near = [m for m in markers if np.linalg.norm(m.centre - true.mean(axis=0)) < 15]
        if near:
            out["corner_err"].append(_corner_error(near[0].corners, true))
    if len(markers) == 4 and len(strips) == 2:
        fit = SF.fit_strips(strips)
        if fit.converged:
            out["detected"] = True
            out["area_err"] = 100 * (SF.area_mm2(p.wound_mask, fit) / p.wound_area_mm2 - 1)
    return out


def measure_sticker(p):
    true = p.marker_quads_px[0]
    found = [s for s in STK.find_stickers(p.rgb) if np.linalg.norm(s.corners.mean(axis=0) - true.mean(axis=0)) < 25]
    out = dict(detected=bool(found), area_err=None, corner_err=[])
    if found:
        out["corner_err"].append(_corner_error(found[0].corners, true))
        out["area_err"] = 100 * (STK.area_mm2(p.wound_mask, found[0]) / p.wound_area_mm2 - 1)
    return out


def run_cell(per_cell, seed, skin, tilt):
    """All photo pairs of one skin tone and tilt. The cell's random stream depends only on the seed, the skin and the tilt."""
    rng = np.random.default_rng([seed, SKINS.index(skin), TILTS.index(tilt)])
    rows = []
    for n in range(per_cell):
        st = draw_settings(rng)
        rows.append(dict(skin=skin, tilt=tilt, n=n, settings=st,
                         strips=measure_strips(photo(strips_scene(st), skin, tilt, st)),
                         sticker=measure_sticker(photo(sticker_scene(st), skin, tilt, st))))
    return rows


def run(per_cell, seed, skins=SKINS, tilts=TILTS, log=print, workers=1):
    """Every cell in a fixed order; `workers` processes share the cells, which does not change any number."""
    cells = [(per_cell, seed, skin, tilt) for skin in skins for tilt in tilts]
    rows = []
    with (ProcessPoolExecutor(workers) if workers > 1 else nullcontext()) as pool:
        for (_, _, skin, tilt), part in zip(cells, (pool.map if pool else map)(run_cell, *zip(*cells))):
            rows += part
            log(f"  {skin:6s} tilt {tilt:4.0f}: strips detected {sum(r['strips']['detected'] for r in part)}/{per_cell}, "
                f"sticker {sum(r['sticker']['detected'] for r in part)}/{per_cell}")
    return rows


def _p95(v):
    return float(np.percentile(np.abs(v), 95)) if len(v) else None


def decide(rows):
    detect = {s: float(np.mean([r["strips"]["detected"] for r in rows if r["skin"] == s])) for s in {r["skin"] for r in rows}}
    acc = {}
    for t in sorted({r["tilt"] for r in rows}):
        both = [r for r in rows if r["tilt"] == t and r["strips"]["detected"] and r["sticker"]["detected"]]
        acc[t] = dict(n=len(both), strips_p95=_p95([r["strips"]["area_err"] for r in both]),
                      sticker_p95=_p95([r["sticker"]["area_err"] for r in both]))
    rule1 = all(v >= DETECT_SHARE for v in detect.values())
    rule2 = all(a["n"] > 0 and a["strips_p95"] <= a["sticker_p95"] for a in acc.values())
    return dict(detection_by_skin=detect, accuracy_by_tilt=acc, rule1_detection=rule1, rule2_accuracy=rule2,
                print_strips=rule1 and rule2)


def report(rows, log=print):
    for ref in ("strips", "sticker"):
        log(f"\n{ref}: by skin tone (detected, area |err| median / p95 %, signed mean %, corner err median / p95 px)")
        for skin in SKINS:
            sub = [r[ref] for r in rows if r["skin"] == skin]
            errs = np.array([s["area_err"] for s in sub if s["area_err"] is not None])
            corners = np.array([c for s in sub for c in s["corner_err"]])
            if len(errs):
                log(f"  {skin:6s} {sum(s['detected'] for s in sub)}/{len(sub)}  {np.median(np.abs(errs)):.2f} / {_p95(errs):.2f}  "
                    f"{errs.mean():+.2f}  {np.median(corners):.2f} / {np.percentile(corners, 95):.2f}")
            else:
                log(f"  {skin:6s} {sum(s['detected'] for s in sub)}/{len(sub)}  nothing measured")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", required=True)
    ap.add_argument("--per-cell", type=int, default=20)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--workers", type=int, default=1, help="processes sharing the cells; the numbers do not depend on it")
    a = ap.parse_args(argv)
    rows = run(a.per_cell, a.seed, workers=a.workers)
    report(rows)
    d = decide(rows)
    print("\naccuracy by tilt (pairs with both detected): " + "; ".join(
        f"{t:.0f} deg n={v['n']} strips p95 {v['strips_p95']:.2f}% vs sticker {v['sticker_p95']:.2f}%" for t, v in d["accuracy_by_tilt"].items()))
    print(f"detection by skin: {d['detection_by_skin']}")
    print(f"DECISION (written rule): rule 1 detection {d['rule1_detection']}, rule 2 accuracy {d['rule2_accuracy']} -> print strips = {d['print_strips']}")
    Path(a.out).write_text(json.dumps(dict(config=dict(per_cell=a.per_cell, seed=a.seed, tilts=TILTS, skins=SKINS, wound_mm2=WOUND_MM2),
                                           decision={k: v for k, v in d.items() if k != "accuracy_by_tilt"} |
                                           {"accuracy_by_tilt": {str(k): v for k, v in d["accuracy_by_tilt"].items()}},
                                           rows=rows), indent=1, default=float) + "\n")
    return d["print_strips"]


if __name__ == "__main__":
    main()
