"""Fairness ablation on Fitzpatrick17k: does calibration shrink the AUROC gap between FST IV-VI and I-III?

Proposal SO5 / Table 1 / Table 2, run on the data we have now instead of waiting for the wound model.

Design (every choice is stated so the paper can quote it):
  * Images: the downloaded Fitzpatrick17k images with a dermatologist FST label. Groups: I-III (light) vs IV-VI (dark),
    from the DERMATOLOGIST label, never from ITA (ITA is part of the intervention, it cannot also define the strata).
  * Each image is shrunk to a long side of --size (default 512, the size the proposal's budgets assume) and run through
    every ablation variant of pipeline.ABLATION_VARIANTS. Calibration is applied at train AND test time
    ("calibrate both"), because a model trained on raw photos and tested on calibrated ones measures domain shift, not
    the calibration.
  * Downstream model: a linear probe. Frozen ImageNet MobileNetV2 (the proposal's edge backbone) turns each image
    (letterboxed to 224) into a 1280-d vector; a standardised, class-balanced L2 logistic regression is trained on it.
    Repeated stratified 5-fold CV (strata = label x skin group); out-of-fold scores are averaged over repeats.
  * Tasks: "inflammatory" (nine_partition_label; the closest Fitzpatrick17k proxy for erythema) and "malignant"
    (three_partition_label).
  * Metrics per group: AUROC, sensitivity, specificity at 0.5 (balanced classes), equalized-odds gap
    (evaluation.evaluate_fairness). Uncertainty: 2000 bootstrap resamples, stratified by group; each variant's gap is
    compared with "none" on the SAME resamples (paired), giving a 95% CI for the change in gap.
  * Colour metrics per group, from the calibrated images: mean skin L*, CCI (std dev of per-image mean skin L*),
    mean skin a* change against the raw image (FR12: should be ~0), share of pixels above L* 95 (blown), CCM rate.

Limits to state with the results: Fitzpatrick17k is clinical dermatology photos, not wounds; a linear probe on frozen
features is a controlled measuring instrument, not the deployed model; labels are noisy; results say nothing about DFU
patients until repeated on wound data with the YOLO model.

Usage:
  .venv/bin/python scripts/fairness_ablation.py features --data ~/Projects/Color-pipeline/data/fitzpatrick17k --out results/fairness
  .venv/bin/python scripts/fairness_ablation.py report   --data ~/Projects/Color-pipeline/data/fitzpatrick17k --out results/fairness
  ... report ... --dark-train-frac 0.05   # light-dominated training, like DFUC 2022 (68 dark images of ~4000)

With all images in training (the default) Fitzpatrick17k shows no gap to close (2026-12-22: inflammatory -0.006,
malignant -0.005, both CIs include 0), so the hypothesis is tested with light-dominated training, --dark-train-frac.
"""

from __future__ import annotations

import argparse
import json
import os
import sys
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np
import pandas as pd

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from colorimetric.evaluation import DARK_GROUP, LIGHT_GROUP, auroc, evaluate_fairness  # noqa: E402
from colorimetric.ita import skin_mask_hsv  # noqa: E402
from colorimetric.pipeline import ABLATION_VARIANTS, process_image  # noqa: E402
from colorimetric.preprocess import letterbox  # noqa: E402

DEFAULT_VARIANTS = ("none", "gray_world", "ssr", "retinex", "retinex_ccm", "full",
                    "full_fitted_gate", "full_ccm_unconstrained", "full_ccm_v1")
TASKS = {
    "inflammatory": lambda d: (d.nine_partition_label == "inflammatory").to_numpy(int),
    "malignant": lambda d: (d.three_partition_label == "malignant").to_numpy(int),
}


def load_index(data: Path) -> pd.DataFrame:
    d = pd.read_csv(data / "fitzpatrick17k.csv")
    have = {f[:-4] for f in os.listdir(data / "images") if f.endswith(".jpg")}
    d = d[d.md5hash.isin(have) & (d.fitzpatrick_scale >= 1)].sort_values("md5hash").reset_index(drop=True)
    d["group"] = np.where(d.fitzpatrick_scale >= 4, DARK_GROUP, LIGHT_GROUP)
    return d


def _shrink(rgb: np.ndarray, size: int) -> np.ndarray:
    s = size / max(rgb.shape[:2])
    return rgb if s >= 1 else cv2.resize(rgb, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)


def _skin_stats(rgb: np.ndarray, mask: np.ndarray) -> tuple[float, float, float]:
    lab = cv2.cvtColor(rgb, cv2.COLOR_RGB2LAB).astype(np.float64)
    L, a = lab[..., 0] * 100 / 255, lab[..., 1] - 128
    blown = float((L > 95).mean())
    if mask.sum() < 100:
        return float("nan"), float("nan"), blown
    return float(L[mask].mean()), float(a[mask].mean()), blown


def _calibrate_one(args):
    path, size, variants = args
    bgr = cv2.imread(str(path), cv2.IMREAD_COLOR)
    if bgr is None:
        return None
    rgb = _shrink(cv2.cvtColor(bgr, cv2.COLOR_BGR2RGB), size)
    mask = skin_mask_hsv(rgb)  # the raw image's skin, so every variant is measured on the same pixels
    out = {}
    for v in variants:
        r = process_image(rgb, ABLATION_VARIANTS[v])
        L, a, blown = _skin_stats(r.image, mask)
        box, _ = letterbox(r.image, 224)
        out[v] = dict(img=box, skin_L=L, skin_a=a, blown=blown, ccm=r.ccm_applied, ita=r.ita_angle,
                      ms=r.timings_ms.get("total", float("nan")))
    return out


def features(args) -> None:
    import tensorflow as tf  # imported here so `report` does not need it

    d = load_index(args.data)
    if args.limit:
        keep = [g.sample(min(len(g), args.limit // 2), random_state=0) for _, g in d.groupby("group")]
        d = pd.concat(keep).sort_values("md5hash").reset_index(drop=True)
    variants = args.variants
    args.out.mkdir(parents=True, exist_ok=True)
    d.to_csv(args.out / "index.csv", index=False)

    net = tf.keras.applications.MobileNetV2(include_top=False, weights="imagenet", pooling="avg", input_shape=(224, 224, 3))
    prep = tf.keras.applications.mobilenet_v2.preprocess_input
    emb = {v: np.zeros((len(d), 1280), np.float32) for v in variants}
    meta = {v: np.full((len(d), 6), np.nan) for v in variants}  # skin_L, skin_a, blown, ccm, ita, ms

    jobs = [(args.data / "images" / f"{h}.jpg", args.size, variants) for h in d.md5hash]
    t0, batch, idx = time.time(), {v: [] for v in variants}, []

    def flush():
        for v in variants:
            x = prep(np.stack(batch[v]).astype(np.float32))
            emb[v][idx] = net.predict(x, verbose=0)
            batch[v].clear()
        idx.clear()

    with ProcessPoolExecutor(max_workers=args.workers) as pool:
        for i, res in enumerate(pool.map(_calibrate_one, jobs, chunksize=4)):
            if res is None:
                print(f"unreadable: {jobs[i][0].name}", file=sys.stderr)
                continue
            for v in variants:
                r = res[v]
                batch[v].append(r["img"])
                meta[v][i] = [r["skin_L"], r["skin_a"], r["blown"], float(r["ccm"]),
                              np.nan if r["ita"] is None else r["ita"], r["ms"]]
            idx.append(i)
            if len(idx) == 64:
                flush()
            if (i + 1) % 200 == 0:
                print(f"{i + 1}/{len(d)} images, {time.time() - t0:.0f} s", flush=True)
        if idx:
            flush()
    for v in variants:
        np.savez_compressed(args.out / f"features_{v}.npz", emb=emb[v], meta=meta[v])
    (args.out / "features.json").write_text(json.dumps({"variants": list(variants), "size": args.size, "n": len(d),
                                                         "seconds": round(time.time() - t0)}, indent=2))
    print(f"done: {len(d)} images x {len(variants)} variants in {time.time() - t0:.0f} s")


def _oof_scores(X: np.ndarray, y: np.ndarray, strata: np.ndarray, repeats: int, seed: int) -> np.ndarray:
    from sklearn.linear_model import LogisticRegression
    from sklearn.model_selection import StratifiedKFold
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler

    scores = np.zeros(len(y))
    for r in range(repeats):
        for tr, te in StratifiedKFold(5, shuffle=True, random_state=seed + r).split(X, strata):
            clf = make_pipeline(StandardScaler(), LogisticRegression(C=0.05, class_weight="balanced", max_iter=3000))
            clf.fit(X[tr], y[tr])
            scores[te] += clf.predict_proba(X[te])[:, 1]
    return scores / repeats


def _skewed_scores(X, y, groups, dark_frac: float, repeats: int, seed: int) -> np.ndarray:
    """The DFUC-like case: the training pool is all I-III images plus only `dark_frac` of the IV-VI images.

    Pool images get out-of-fold scores (5-fold, as in _oof_scores); IV-VI images outside the pool are never trained on
    and get the mean score of the five fold models. Averaged over `repeats` draws of which dark images join the pool.
    """
    from sklearn.linear_model import LogisticRegression
    from sklearn.model_selection import StratifiedKFold
    from sklearn.pipeline import make_pipeline
    from sklearn.preprocessing import StandardScaler

    scores, dark_idx = np.zeros(len(y)), np.flatnonzero(groups == DARK_GROUP)
    for r in range(repeats):
        rng = np.random.default_rng(seed + r)
        in_pool = groups != DARK_GROUP
        in_pool[rng.choice(dark_idx, int(round(dark_frac * len(dark_idx))), replace=False)] = True
        pool, rest = np.flatnonzero(in_pool), np.flatnonzero(~in_pool)
        strata = y[pool] * 2 + (groups[pool] == DARK_GROUP)
        for tr, te in StratifiedKFold(5, shuffle=True, random_state=seed + r).split(pool, strata):
            clf = make_pipeline(StandardScaler(), LogisticRegression(C=0.05, class_weight="balanced", max_iter=3000))
            clf.fit(X[pool[tr]], y[pool[tr]])
            scores[pool[te]] += clf.predict_proba(X[pool[te]])[:, 1]
            if len(rest):
                scores[rest] += clf.predict_proba(X[rest])[:, 1] / 5
    return scores / repeats


def _gap(y, s, g, idx):
    yl, sl, gl = y[idx], s[idx], g[idx]
    a = [auroc(yl[gl == k], sl[gl == k]) for k in (LIGHT_GROUP, DARK_GROUP)]
    return a[0] - a[1], a[0], a[1]  # signed: positive = light skin better


def report(args) -> None:
    d = pd.read_csv(args.out / "index.csv")
    variants = [v for v in args.variants if (args.out / f"features_{v}.npz").exists()]
    groups = d.group.to_numpy()
    # Images are scored out of fold on ALL data; metrics are then read on one half only, so a configuration chosen on
    # "dev" can be confirmed on "test" (split by the first hex digit of the md5, fixed and independent of the labels).
    first = d.md5hash.str[0].map(lambda c: int(c, 16)).to_numpy()
    sel = np.ones(len(d), bool) if args.subset == "all" else ((first % 2 == 0) == (args.subset == "dev"))
    rng = np.random.default_rng(0)
    light = np.flatnonzero((groups == LIGHT_GROUP) & sel)
    dark = np.flatnonzero((groups == DARK_GROUP) & sel)
    everything = np.concatenate([light, dark])
    boots = [np.concatenate([rng.choice(light, len(light)), rng.choice(dark, len(dark))]) for _ in range(args.boot)]

    raw_meta = np.load(args.out / "features_none.npz")["meta"]
    colour_rows, fair_rows = [], []
    for v in variants:
        z = np.load(args.out / f"features_{v}.npz")
        X, meta = z["emb"], z["meta"]
        for grp in (LIGHT_GROUP, DARK_GROUP):
            m = groups == grp
            colour_rows.append({
                "variant": v, "group": grp, "n": int(m.sum()),
                "mean skin L*": np.nanmean(meta[m, 0]),
                "CCI (sd of mean skin L*)": np.nanstd(meta[m, 0]),
                "skin a* change vs raw": np.nanmean(meta[m, 1] - raw_meta[m, 1]),
                "% pixels L*>95": 100 * np.nanmean(meta[m, 2]),
                "% CCM applied": 100 * np.nanmean(meta[m, 3]),
                "median ms (512 px)": np.nanmedian(meta[m, 5]),
            })
        for task, label in TASKS.items():
            y = label(d)
            if args.dark_train_frac >= 1:
                s = _oof_scores(X, y, y * 2 + (groups == DARK_GROUP), args.repeats, seed=0)
            else:
                s = _skewed_scores(X, y, groups, args.dark_train_frac, args.repeats, seed=0)
            rep = evaluate_fairness(y[sel], s[sel], groups[sel], threshold=0.5)
            fair_rows.append(dict(task=task, variant=v, scores=s, y=y, rep=rep))

    out_rows = []
    for task in TASKS:
        rows = {r["variant"]: r for r in fair_rows if r["task"] == task}
        base = rows.get("none")
        base_b = None if base is None else np.array([_gap(base["y"], base["scores"], groups, b)[0] for b in boots])
        for v, r in rows.items():
            gb = np.array([_gap(r["y"], r["scores"], groups, b) for b in boots])
            gap, al, ad = _gap(r["y"], r["scores"], groups, everything)
            row = {"task": task, "variant": v,
                   "AUROC I-III": al, "AUROC IV-VI": ad, "gap (I-III minus IV-VI)": gap,
                   "gap 95% CI": f"[{np.percentile(gb[:, 0], 2.5):.3f}, {np.percentile(gb[:, 0], 97.5):.3f}]",
                   "AUROC IV-VI 95% CI": f"[{np.percentile(gb[:, 2], 2.5):.3f}, {np.percentile(gb[:, 2], 97.5):.3f}]",
                   "sens gap": r["rep"].sensitivity_gap, "spec gap": r["rep"].specificity_gap,
                   "EO gap": r["rep"].equalized_odds_gap}
            if base_b is not None and v != "none":
                diff = np.abs(gb[:, 0]) - np.abs(base_b)
                row["change in |gap| vs none"] = abs(gap) - abs(_gap(base["y"], base["scores"], groups, everything)[0])
                row["change 95% CI"] = f"[{np.percentile(diff, 2.5):.3f}, {np.percentile(diff, 97.5):.3f}]"
                row["P(|gap| not smaller)"] = float(np.mean(diff >= 0))
            out_rows.append(row)

    fair = pd.DataFrame(out_rows)
    colour = pd.DataFrame(colour_rows)
    tag = ("" if args.dark_train_frac >= 1 else f"_darktrain{args.dark_train_frac:g}") + ("" if args.subset == "all" else f"_{args.subset}")
    fair.to_csv(args.out / f"fairness_table{tag}.csv", index=False)
    colour.to_csv(args.out / "colour_table.csv", index=False)
    pd.set_option("display.width", 250, "display.max_columns", 30, "display.float_format", "{:.3f}".format)
    print(colour.to_string(index=False))
    print()
    print(fair.to_string(index=False))
    print(f"\n{len(everything)} images evaluated, subset {args.subset} ({len(light)} I-III, {len(dark)} IV-VI), "
          f"{args.repeats}x5-fold CV, {args.boot} bootstrap resamples. Written to {args.out}/")


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("step", choices=("features", "report"))
    p.add_argument("--data", type=Path, required=True, help="Fitzpatrick17k folder with fitzpatrick17k.csv and images/")
    p.add_argument("--out", type=Path, default=Path("results/fairness"))
    p.add_argument("--variants", nargs="+", default=list(DEFAULT_VARIANTS), choices=list(ABLATION_VARIANTS))
    p.add_argument("--size", type=int, default=512, help="long side the photo is calibrated at")
    p.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    p.add_argument("--limit", type=int, default=0, help="balanced subsample for a quick trial (0 = all)")
    p.add_argument("--repeats", type=int, default=3)
    p.add_argument("--boot", type=int, default=2000)
    p.add_argument("--subset", choices=("all", "dev", "test"), default="all",
                   help="evaluate on the dev or test half (choose settings on dev, report them once on test)")
    p.add_argument("--dark-train-frac", type=float, default=1.0,
                   help="share of IV-VI images allowed in training (1 = all, plain CV; 0 = train on I-III only, "
                        "the DFUC-like case where the bias appears)")
    a = p.parse_args()
    a.data = a.data.expanduser()
    if a.step == "features":
        features(a)
    else:
        report(a)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
