"""Robustness check for fairness_ablation.py: do the results hold when the network is fine-tuned instead of frozen?

Light-only training (the DFUC-like case), inflammatory task. For each variant: calibrate every image (512 px long side,
letterbox 224), then 5-fold CV over the FST I-III images; each fold fine-tunes ImageNet MobileNetV2 (top layers unfrozen,
class-balanced loss) and scores its held-out I-III images and ALL FST IV-VI images (IV-VI scores averaged over the five
fold models). Folds and seeds are the same for every variant, so differences come from the calibration.

  .venv/bin/python scripts/finetune_check.py --data ~/Projects/Color-pipeline/data/fitzpatrick17k \
      --out ~/Projects/Color-pipeline/results/finetune --variants none full msr_ccm_specular
"""

from __future__ import annotations

import argparse
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "src"))
from fairness_ablation import _shrink, load_index  # noqa: E402
from colorimetric.evaluation import DARK_GROUP, LIGHT_GROUP, auroc  # noqa: E402
from colorimetric.pipeline import ABLATION_VARIANTS, process_image  # noqa: E402
from colorimetric.preprocess import letterbox  # noqa: E402


def _calibrated_224(args):
    import cv2

    path, size, variant = args
    rgb = _shrink(cv2.cvtColor(cv2.imread(str(path)), cv2.COLOR_BGR2RGB), size)
    return letterbox(process_image(rgb, ABLATION_VARIANTS[variant]).image, 224)[0]


def _model(tf, unfreeze: int):
    base = tf.keras.applications.MobileNetV2(include_top=False, weights="imagenet", pooling="avg", input_shape=(224, 224, 3))
    for layer in base.layers[:-unfreeze]:
        layer.trainable = False
    for layer in base.layers:  # keep BatchNorm statistics frozen: small data
        if isinstance(layer, tf.keras.layers.BatchNormalization):
            layer.trainable = False
    x = tf.keras.layers.Dropout(0.3)(base.output)
    out = tf.keras.layers.Dense(1, activation="sigmoid")(x)
    m = tf.keras.Model(base.input, out)
    m.compile(optimizer=tf.keras.optimizers.Adam(1e-4), loss="binary_crossentropy")
    return m


def main() -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--data", type=Path, required=True)
    p.add_argument("--out", type=Path, required=True)
    p.add_argument("--variants", nargs="+", default=["none", "full", "msr_ccm_specular"], choices=list(ABLATION_VARIANTS))
    p.add_argument("--epochs", type=int, default=4)
    p.add_argument("--unfreeze", type=int, default=30, help="number of top MobileNetV2 layers trained")
    p.add_argument("--boot", type=int, default=2000)
    p.add_argument("--workers", type=int, default=max(1, (os.cpu_count() or 2) - 2))
    a = p.parse_args()
    a.data, a.out = a.data.expanduser(), a.out.expanduser()
    a.out.mkdir(parents=True, exist_ok=True)

    import tensorflow as tf
    from sklearn.model_selection import StratifiedKFold

    d = load_index(a.data)
    y = (d.nine_partition_label == "inflammatory").to_numpy(int)
    groups = d.group.to_numpy()
    light, dark = np.flatnonzero(groups == LIGHT_GROUP), np.flatnonzero(groups == DARK_GROUP)
    prep = tf.keras.applications.mobilenet_v2.preprocess_input
    pos = y[light].mean()
    weights = {0: 0.5 / (1 - pos), 1: 0.5 / pos}

    results = {}
    for v in a.variants:
        cache = a.out / f"images_{v}.npy"
        if cache.exists():
            imgs = np.load(cache)
        else:
            jobs = [(a.data / "images" / f"{h}.jpg", 512, v) for h in d.md5hash]
            with ProcessPoolExecutor(max_workers=a.workers) as pool:
                imgs = np.stack(list(pool.map(_calibrated_224, jobs, chunksize=8)))
            np.save(cache, imgs)
        X = prep(imgs.astype(np.float32))
        scores = np.zeros(len(d))
        for k, (tr, te) in enumerate(StratifiedKFold(5, shuffle=True, random_state=0).split(light, y[light])):
            tf.keras.utils.set_random_seed(k)
            m = _model(tf, a.unfreeze)
            m.fit(X[light[tr]], y[light[tr]], epochs=a.epochs, batch_size=32, class_weight=weights, verbose=0)
            scores[light[te]] = m.predict(X[light[te]], verbose=0).ravel()
            scores[dark] += m.predict(X[dark], verbose=0).ravel() / 5
            print(f"{v}: fold {k + 1}/5 done", flush=True)
        np.save(a.out / f"scores_{v}.npy", scores)
        results[v] = scores

    rng = np.random.default_rng(0)
    boots = [(rng.choice(light, len(light)), rng.choice(dark, len(dark))) for _ in range(a.boot)]

    def stats(s, li, di):
        al, ad = auroc(y[li], s[li]), auroc(y[di], s[di])
        return al, ad, al - ad

    base = np.array([stats(results[a.variants[0]], li, di) for li, di in boots])
    rows = {}
    print(f"\nfine-tuned MobileNetV2, light-only training, inflammatory; vs {a.variants[0]} (paired bootstrap, {a.boot})")
    print(f"{'variant':20s} {'AUROC I-III':>11s} {'AUROC IV-VI':>11s} {'gap':>7s}  {'IV-VI change 95% CI':>22s}  {'|gap| change 95% CI':>22s}")
    for v, s in results.items():
        al, ad, g = stats(s, light, dark)
        b = np.array([stats(s, li, di) for li, di in boots])
        dd, dg = b[:, 1] - base[:, 1], np.abs(b[:, 2]) - np.abs(base[:, 2])
        ci = lambda x: f"[{np.percentile(x, 2.5):+.3f}, {np.percentile(x, 97.5):+.3f}]"
        print(f"{v:20s} {al:11.3f} {ad:11.3f} {g:7.3f}  {ci(dd):>22s}  {ci(dg):>22s}")
        rows[v] = {"auroc_light": al, "auroc_dark": ad, "gap": g, "dark_change_ci": ci(dd), "abs_gap_change_ci": ci(dg)}
    (a.out / "finetune_results.json").write_text(json.dumps({"epochs": a.epochs, "unfreeze": a.unfreeze, "rows": rows}, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
