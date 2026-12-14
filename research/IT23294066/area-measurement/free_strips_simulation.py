"""Monte Carlo test of hand-placed reference pieces: is a layout of two separate strips still as accurate as the 50 mm
sticker when the strips' places relative to each other are unknown and have to be fitted from the photo?

The second experiment after layout_simulation.py; plan and decision rule in experiments/2026-12-15_independent_strips.md,
written before the first run. Same camera, settings and per-setting random streams as layout_simulation.py, so the two
fits below see exactly the same tilt directions and corner noise in every trial (a paired comparison):
  ml_rigid  all markers form one rigid piece whose layout is known
  ml_free   every piece (sticker, strip, single marker) was placed by hand: its position and angle are fitted
Both are the maximum-likelihood fit of reference_layouts.fit_pieces; for a one-piece layout they are the same fit.

    python free_strips_simulation.py --out results.json [--trials 2000] [--seed 0]
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import layout_simulation as LS  # noqa: E402
import reference_layouts as RL  # noqa: E402

TILTS, AREAS, SIGMAS, PX_PER_MM = LS.TILTS, LS.AREAS, LS.SIGMAS, LS.PX_PER_MM
FITS = ("ml_rigid", "ml_free")
PRIMARY = LS.PRIMARY
CANDIDATE = ("strips12", "ml_free")
REFERENCE = ("sticker50", "ml_rigid")


def errors_pct(layout, area_mm2, tilt_deg, sigma, scaled, fit, trials, rng):
    """Signed relative area errors (%) of `trials` simulated photos, and how many fits did not converge.
    The random draws (tilt direction, then corner noise for every marker in layout order) are the same as in
    layout_simulation.errors_pct, whichever fit is used."""
    pieces = RL.LAYOUTS[layout](RL.radius_for_area(area_mm2))
    world = np.concatenate([m.corners() for m in RL.markers_of(pieces)])
    noise = np.repeat([LS.corner_sigma(m.side, sigma, scaled) for m in RL.markers_of(pieces)], 4)[:, None]
    sizes = [4 * len(p) for p in pieces]
    if fit == "ml_rigid":
        locals_ = [world]
    elif fit == "ml_free":
        locals_ = [RL.piece_corners_local(p) for p in pieces]
    else:
        raise ValueError(f"unknown fit {fit!r}")
    outline = RL.wound_outline(area_mm2)
    truth = RL.polygon_area(outline)
    out, failed = np.empty(trials), 0
    for i in range(trials):
        h = RL.camera_homography(tilt_deg, rng.uniform(0.0, 360.0), PX_PER_MM)
        found = RL.apply(h, world) + rng.normal(size=world.shape) * noise
        observed = [found] if fit == "ml_rigid" else np.split(found, np.cumsum(sizes)[:-1])
        result = RL.fit_pieces(locals_, observed)
        failed += not result.converged
        out[i] = 100 * (RL.measured_area_mm2(result.h, RL.apply(h, outline)) - truth) / truth
    return out, failed


def goes_forward(primary):
    """The written rule: the candidate's 95th percentile |error| is not larger than the reference's at any tilt.
    `primary` maps tilt -> (layout, fit) -> summary for the primary setting."""
    return all(primary[t][CANDIDATE]["p95_abs"] <= primary[t][REFERENCE]["p95_abs"] for t in TILTS)


def run(trials, seed):
    cells = []
    for ia, area in enumerate(AREAS):
        for isg, sigma in enumerate(SIGMAS):
            for scaled in (False, True):
                for it, tilt in enumerate(TILTS):
                    for il, layout in enumerate(RL.LAYOUTS):
                        for fit in FITS:
                            rng = np.random.default_rng([seed, ia, isg, int(scaled), it, il])  # as layout_simulation
                            errs, failed = errors_pct(layout, area, tilt, sigma, scaled, fit, trials, rng)
                            cells.append(dict(area_mm2=area, sigma_px=sigma, scaled=scaled, tilt_deg=tilt, layout=layout,
                                              fit=fit, not_converged=failed, **LS.summarise(errs)))
    return cells


def table(cells, title, **where):
    rows = [c for c in cells if all(c[k] == v for k, v in where.items())]
    cols = [(lay, fit) for lay in RL.LAYOUTS for fit in FITS if not (len(RL.LAYOUTS[lay](10.0)) == 1 and fit == "ml_free")]
    print(f"\n{title}  (median / p95 |area error| %)\n  tilt " + "".join(f"{lay + ' ' + fit[3:]:>18}" for lay, fit in cols))
    for t in TILTS:
        cell = {(c["layout"], c["fit"]): c for c in rows if c["tilt_deg"] == t}
        print(f"  {t:4.0f} " + "".join(f"{cell[k]['median_abs']:>9.2f} /{cell[k]['p95_abs']:>6.2f}" for k in cols))


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", required=True)
    ap.add_argument("--trials", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args(argv)

    cells = run(a.trials, a.seed)
    primary = {t: {(c["layout"], c["fit"]): c for c in cells
                   if c["tilt_deg"] == t and all(c[k] == v for k, v in PRIMARY.items())} for t in TILTS}
    go = goes_forward(primary)

    table(cells, f"PRIMARY: wound {PRIMARY['area_mm2']:.0f} mm², corner noise {PRIMARY['sigma_px']} px", **PRIMARY)
    table(cells, "Pessimistic: small markers' corners noisier by sqrt(50/side)", area_mm2=AREAS[0], sigma_px=SIGMAS[0], scaled=True)
    for area in AREAS[1:]:
        table(cells, f"Wound {area:.0f} mm², noise {SIGMAS[0]} px", area_mm2=area, sigma_px=SIGMAS[0], scaled=False)
    for sigma in SIGMAS[1:]:
        table(cells, f"Wound {AREAS[0]:.0f} mm², noise {sigma} px", area_mm2=AREAS[0], sigma_px=sigma, scaled=False)
    print(f"\nfits that did not converge: {sum(c['not_converged'] for c in cells)} of {len(cells) * a.trials}")
    print(f"DECISION (written rule): {CANDIDATE[0]} ({CANDIDATE[1]}) goes forward = {go}")

    rule = (f"{CANDIDATE} goes forward if its 95th percentile |area error| is not larger than {REFERENCE}'s at every tilt "
            f"{TILTS[0]:.0f}-{TILTS[-1]:.0f} deg, wound {PRIMARY['area_mm2']:.0f} mm², corner noise {PRIMARY['sigma_px']} px")
    config = dict(trials=a.trials, seed=a.seed, px_per_mm=PX_PER_MM, image=[RL.IMAGE_W, RL.IMAGE_H], hfov_deg=RL.HFOV_DEG,
                  gap_mm=RL.GAP_MM, strip_spacing_mm=RL.STRIP_SPACING_MM, tilts=TILTS, areas=AREAS, sigmas=SIGMAS, fits=FITS)
    Path(a.out).write_text(json.dumps(dict(config=config, decision=dict(rule=rule, goes_forward=go), cells=cells),
                                      indent=1) + "\n")
    return go


if __name__ == "__main__":
    main()
