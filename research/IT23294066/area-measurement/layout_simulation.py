"""Monte Carlo comparison of reference layouts (reference_layouts.py) under camera tilt and corner-finding noise.

A model, not a measurement: the plan, its assumptions and the decision rule are in
experiments/2026-12-14_reference_layouts.md, written before the first run. For every setting (wound area, corner noise,
noise variant, tilt, layout) the wound area is estimated `trials` times with a random tilt direction and random corner noise,
and the relative area errors are summarised. Each setting has its own random stream derived from the seed, so a setting's
numbers do not depend on which other settings were run.

    python layout_simulation.py --out results.json [--trials 2000] [--seed 0]
"""
import argparse
import json
import math
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import reference_layouts as RL  # noqa: E402

TILTS = (0.0, 10.0, 20.0, 30.0, 40.0)
AREAS = (400.0, 100.0, 1600.0)   # mm²; the first is the primary setting
SIGMAS = (1.3, 0.65, 2.6)        # px per coordinate; the first is the primary setting
PX_PER_MM = 10.0
REF_SIDE_MM = 50.0               # the marker whose corner precision was measured (area_simulation.py)
PRIMARY = dict(area_mm2=AREAS[0], sigma_px=SIGMAS[0], scaled=False)
CANDIDATE, CURRENT = "strips12", "sticker50"


def corner_sigma(side_mm, sigma_px, scaled):
    """Corner noise of a marker. scaled=True is the pessimistic variant: precision falls with sqrt of the edge length."""
    return sigma_px * math.sqrt(REF_SIDE_MM / side_mm) if scaled else sigma_px


def errors_pct(layout, area_mm2, tilt_deg, sigma, scaled, trials, rng):
    """Signed relative area error (%) of `trials` simulated photos of one layout."""
    markers = RL.markers_of(RL.LAYOUTS[layout](RL.radius_for_area(area_mm2)))
    corners_mm = np.concatenate([m.corners() for m in markers])
    noise = np.repeat([corner_sigma(m.side, sigma, scaled) for m in markers], 4)[:, None]
    outline = RL.wound_outline(area_mm2)
    truth = RL.polygon_area(outline)
    out = np.empty(trials)
    for i in range(trials):
        h = RL.camera_homography(tilt_deg, rng.uniform(0.0, 360.0), PX_PER_MM)
        found = RL.apply(h, corners_mm) + rng.normal(size=corners_mm.shape) * noise
        out[i] = 100 * (RL.measured_area_mm2(RL.fit_homography(corners_mm, found), RL.apply(h, outline)) - truth) / truth
    return out


def summarise(errs):
    a = np.abs(errs)
    return dict(median_abs=float(np.median(a)), p95_abs=float(np.percentile(a, 95)), max_abs=float(a.max()),
                mean=float(errs.mean()))


def strips_go_forward(primary):
    """The written rule: the strips' 95th percentile |error| is not larger than the 50 mm sticker's at any tilt.
    `primary` maps tilt -> layout -> summary for the primary setting."""
    return all(primary[t][CANDIDATE]["p95_abs"] <= primary[t][CURRENT]["p95_abs"] for t in TILTS)


def run(trials, seed):
    cells = []
    for ia, area in enumerate(AREAS):
        for isg, sigma in enumerate(SIGMAS):
            for scaled in (False, True):
                for it, tilt in enumerate(TILTS):
                    for il, layout in enumerate(RL.LAYOUTS):
                        rng = np.random.default_rng([seed, ia, isg, int(scaled), it, il])
                        errs = errors_pct(layout, area, tilt, sigma, scaled, trials, rng)
                        cells.append(dict(area_mm2=area, sigma_px=sigma, scaled=scaled, tilt_deg=tilt, layout=layout,
                                          **summarise(errs)))
    return cells


def table(cells, title, **where):
    rows = [c for c in cells if all(c[k] == v for k, v in where.items())]
    names = list(RL.LAYOUTS)
    print(f"\n{title}\n  tilt  " + "".join(f"{n:>22}" for n in names) + "\n        " + "".join(f"{'median / p95 |err| %':>22}" for _ in names))
    for t in TILTS:
        line = "".join(f"{next(c for c in rows if c['tilt_deg'] == t and c['layout'] == n)['median_abs']:>12.2f} /"
                       f"{next(c for c in rows if c['tilt_deg'] == t and c['layout'] == n)['p95_abs']:>7.2f}" for n in names)
        print(f"  {t:4.0f}  {line}")


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--out", required=True)
    ap.add_argument("--trials", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=0)
    a = ap.parse_args(argv)

    cells = run(a.trials, a.seed)
    primary = {t: {c["layout"]: c for c in cells if c["tilt_deg"] == t and all(c[k] == v for k, v in PRIMARY.items())}
               for t in TILTS}
    go = strips_go_forward(primary)

    table(cells, f"PRIMARY: wound {PRIMARY['area_mm2']:.0f} mm², corner noise {PRIMARY['sigma_px']} px for every marker", **PRIMARY)
    table(cells, "Pessimistic: small markers' corners noisier by sqrt(50/side)", area_mm2=AREAS[0], sigma_px=SIGMAS[0], scaled=True)
    for area in AREAS[1:]:
        table(cells, f"Wound {area:.0f} mm², noise {SIGMAS[0]} px", area_mm2=area, sigma_px=SIGMAS[0], scaled=False)
    for sigma in SIGMAS[1:]:
        table(cells, f"Wound {AREAS[0]:.0f} mm², noise {sigma} px", area_mm2=AREAS[0], sigma_px=sigma, scaled=False)
    print(f"\nDECISION (written rule): {CANDIDATE} goes forward = {go}")

    rule = (f"{CANDIDATE} goes forward if its 95th percentile |area error| is not larger than {CURRENT}'s at every tilt "
            f"{TILTS[0]:.0f}-{TILTS[-1]:.0f} deg, wound {PRIMARY['area_mm2']:.0f} mm², corner noise {PRIMARY['sigma_px']} px")
    config = dict(trials=a.trials, seed=a.seed, px_per_mm=PX_PER_MM, image=[RL.IMAGE_W, RL.IMAGE_H], hfov_deg=RL.HFOV_DEG,
                  gap_mm=RL.GAP_MM, strip_spacing_mm=RL.STRIP_SPACING_MM, tilts=TILTS, areas=AREAS, sigmas=SIGMAS)
    Path(a.out).write_text(json.dumps(dict(config=config, decision=dict(rule=rule, strips_go_forward=go), cells=cells),
                                      indent=1) + "\n")
    return go


if __name__ == "__main__":
    main()
