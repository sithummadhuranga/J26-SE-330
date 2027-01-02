"""Score a U-Net baseline with exactly the code that scores YOLO (eval_seg.score and summarise).

    python eval_unet.py --weights best.pt --split-dir <yolo_dfuc>/images/val --dfuc-train <DFUC2022_train_release> --sweep
    python eval_unet.py --weights best.pt --split-dir <yolo_dfuc>/images/test --dfuc-train <...> --threshold 0.5 --out test.json

Choose the pixel threshold on `val` with --sweep, then keep it fixed. Never sweep on `test`.
"""
import argparse
import hashlib
import json
import sys
from pathlib import Path

import numpy as np
import torch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "training"))
from eval_seg import score, summarise  # noqa: E402
from train_unet import Wounds, to_tensor  # noqa: E402
from unet_model import build_model  # noqa: E402

GRID = tuple(round(0.1 * k, 1) for k in range(1, 10))


def load(path, device):
    ck = torch.load(path, map_location=device, weights_only=True)
    model = build_model(ck["arch"], pretrained=False, base=ck["base"])
    model.load_state_dict(ck["model"])
    return model.to(device).eval()


@torch.no_grad()
def probabilities(model, data, device):
    """Per photo: id, ground truth mask and the predicted ulcer probability of every pixel."""
    out = []
    for i in range(len(data)):
        rgb, mask = data.read(i)
        p = torch.sigmoid(model(to_tensor(rgb)[None].to(device)))[0, 0].cpu().numpy()
        out.append((data.paths[i].stem, mask > 127, p))
    return out


def rows_at(probs, threshold):
    """eval_seg's per-photo rows for the mask above a threshold, handed over as one instance."""
    return score([(i, gt, (p > threshold)[None], np.array([1.0])) for i, gt, p in probs], 0.5)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--weights", required=True)
    ap.add_argument("--split-dir", required=True)
    ap.add_argument("--dfuc-train", required=True)
    ap.add_argument("--threshold", type=float)
    ap.add_argument("--sweep", action="store_true")
    ap.add_argument("--out")
    ap.add_argument("--device", default="mps" if torch.backends.mps.is_available() else "cpu")
    a = ap.parse_args(argv)
    if a.sweep == (a.threshold is not None):
        ap.error("give either --sweep (on val) or --threshold")
    if a.sweep and Path(a.split_dir).name == "test":
        ap.error("the threshold is never chosen on the test photos")
    probs = probabilities(load(a.weights, a.device), Wounds(a.split_dir, Path(a.dfuc_train) / "DFUC2022_train_masks"), a.device)
    if a.sweep:
        res = {t: summarise(rows_at(probs, t)) for t in GRID}
        for t, s in res.items():
            print(f"{t:.1f}  mean Dice {s['mean_dice']:.4f}  pooled {s['pooled_dice']:.4f}  missed {s['images_missed']}")
        print("best threshold on this split:", max(res, key=lambda t: res[t]["mean_dice"]))
        return
    rows = rows_at(probs, a.threshold)
    summary = summarise(rows) | dict(threshold=a.threshold, split_dir=a.split_dir,
                                     weights_sha256=hashlib.sha256(Path(a.weights).read_bytes()).hexdigest()[:16])
    print(json.dumps(summary, indent=1))
    if a.out:
        Path(a.out).write_text(json.dumps(dict(summary=summary, per_image=rows), indent=1) + "\n")


if __name__ == "__main__":
    main()
