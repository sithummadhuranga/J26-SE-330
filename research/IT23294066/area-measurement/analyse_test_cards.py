"""The written analysis of the printed card test (experiments/2026-12-20_printed_cards.md), fixed before any photo was taken.

    python analyse_test_cards.py results.csv          (results.csv from measure_test_cards.py)

A cell is one disc size, condition and phone; repeats are averaged first, because photos of the same card are not independent.
"""
import argparse
import csv
import math
from collections import defaultdict

import numpy as np

A, B = "sticker", "strips_inline"
CURVED, FLAT = ("pipe_large", "pipe_small"), ("flat", "tilted")
MARGIN = 2.0               # percentage points of mean |area error|, for the flat question
TARGET = 10.0              # the proposal's area target (%)
MEASURED_SHARE = 0.95      # a reference measured in fewer of its photos leaves the question unanswered in its favour
T975 = {1: 12.706, 2: 4.303, 3: 3.182, 4: 2.776, 5: 2.571, 6: 2.447, 7: 2.365, 8: 2.306, 9: 2.262, 10: 2.228, 11: 2.201}


def cell_differences(rows, conditions):
    """Strips minus sticker in mean |area error| (percentage points), one value per cell that has both."""
    cells = defaultdict(lambda: defaultdict(list))
    for r in rows:
        if r["status"] == "ok" and r["condition"] in conditions:
            cells[r["phone"], r["condition"], float(r["nominal"])][r["arrangement"]].append(abs(float(r["error_pct"])))
    return np.array([np.mean(c[B]) - np.mean(c[A]) for _, c in sorted(cells.items()) if c[A] and c[B]])


def interval(d):
    """Mean and two-sided 95% t interval of the paired cell differences (t from a table, up to 12 cells)."""
    n = len(d)
    if n < 2 or n - 1 not in T975:
        raise ValueError(f"{n} complete cells: the plan has 12")
    half = T975[n - 1] * np.std(d, ddof=1) / math.sqrt(n)
    return float(d.mean()), float(d.mean() - half), float(d.mean() + half)


def measured_share(rows, conditions, arrangement):
    """Share of an arrangement's photos that were measured. Half of the photos of each condition show each arrangement
    (three cards each, the same phones and repeats), so a photo that failed does not need to name its card."""
    photos = [r for r in rows if r["condition"] in conditions]
    return sum(r["status"] == "ok" and r["arrangement"] == arrangement for r in photos) / (len(photos) / 2)


def verdicts(rows):
    """Per question: the interval (None when there are not two complete cells), the share measured per reference, and the
    verdict in the strips' favour, which needs the strips to be measured in at least MEASURED_SHARE of their photos."""
    out = {}
    for name, conditions, limit in (("curved", CURVED, 0.0), ("flat", FLAT, MARGIN)):
        d = cell_differences(rows, conditions)
        ci = interval(d) if len(d) >= 2 else None
        share = {arr: measured_share(rows, conditions, arr) for arr in (A, B)}
        out[name] = dict(cells=len(d), interval=ci, share=share,
                         answered=share[B] >= MEASURED_SHARE and ci is not None,
                         holds=share[B] >= MEASURED_SHARE and ci is not None and ci[2] < limit)
    return out


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("results")
    with open(ap.parse_args(argv).results, newline="") as f:
        rows = list(csv.DictReader(f))
    ok = [r for r in rows if r["status"] == "ok"]
    print(f"{len(rows)} photos, measured {len(ok)}; phones {sorted({r['phone'] for r in rows})}")
    for r in rows:
        if r["status"] != "ok":
            print("  not measured:", r["condition"], r["photo"], "-", r["status"])
    for cond in FLAT + CURVED:
        for arr in (A, B):
            e = np.array([float(r["error_pct"]) for r in ok if r["condition"] == cond and r["arrangement"] == arr])
            if len(e):
                print(f"  {cond:10s} {arr:14s} n={len(e):3d}  mean {e.mean():+6.2f}%  median |e| {np.median(abs(e)):5.2f}%  max {abs(e).max():5.2f}%  "
                      f"within {TARGET:.0f}%: {np.mean(abs(e) <= TARGET):.0%}")
    print("strips minus sticker, mean |area error|, percentage points (95% interval):")
    for (name, v), claim in zip(verdicts(rows).items(), ("strips more accurate", f"strips not worse by {MARGIN:.1f} points")):
        ci = "not computable" if v["interval"] is None else "%+.2f [%+.2f, %+.2f]" % v["interval"]
        answer = ("yes" if v["holds"] else "no") if v["answered"] else "NOT ANSWERED (too few strip photos measured)"
        print(f"  {name:6s} {ci} from {v['cells']} cells; measured: strips {v['share'][B]:.0%}, sticker {v['share'][A]:.0%} -> {claim}: {answer}")


if __name__ == "__main__":
    main()
