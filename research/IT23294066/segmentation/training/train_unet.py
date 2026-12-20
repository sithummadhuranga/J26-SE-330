"""Train a U-Net baseline on the split that YOLO11n-seg was trained on (plan: experiments/2026-12-20_unet_baseline.md).

    python train_unet.py --images <yolo_dfuc>/images --dfuc-train <DFUC2022_train_release> --arch resnet34 --name unet_r34_seed0

Only the train and val photos are read; the test photos are never opened here. Every random choice follows from --seed, the
epoch and the photo, so a run that was stopped continues with --resume exactly as if it had not been. Writes best.pt
(highest validation mean Dice at threshold 0.5), last.pt (to resume), results.csv and args.json.
"""
import argparse
import csv
import json
import math
import os
import sys
import time
from pathlib import Path

import cv2
import numpy as np
import torch
from torch.nn import functional as F
from torch.utils.data import DataLoader, Dataset

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "evaluation"))
from eval_seg import THRESHOLD, dice_iou  # noqa: E402
from unet_model import ARCHS, build_model  # noqa: E402

MEAN, STD = np.array([0.485, 0.456, 0.406], np.float32), np.array([0.229, 0.224, 0.225], np.float32)   # ImageNet
DEGREES, SHIFT, SCALE, FLIP, BRIGHTNESS = 15.0, 0.1, 0.5, 0.5, 0.1     # Run 1's ranges, without mosaic
PAD = 114                                                               # grey border, as Ultralytics uses


def to_tensor(rgb):
    return torch.from_numpy(((rgb.astype(np.float32) / 255.0 - MEAN) / STD).transpose(2, 0, 1))


def augment(rgb, mask, rng):
    """One random rotation, scale, shift, flip and brightness change; the photo and its mask move together."""
    h, w = mask.shape
    m = cv2.getRotationMatrix2D((w / 2, h / 2), rng.uniform(-DEGREES, DEGREES), rng.uniform(1 - SCALE, 1 + SCALE))
    m[:, 2] += rng.uniform(-SHIFT, SHIFT, 2) * (w, h)
    rgb = cv2.warpAffine(rgb, m, (w, h), flags=cv2.INTER_LINEAR, borderValue=(PAD, PAD, PAD))
    mask = cv2.warpAffine(mask, m, (w, h), flags=cv2.INTER_LINEAR, borderValue=0)
    if rng.random() < FLIP:
        rgb, mask = rgb[:, ::-1], mask[:, ::-1]
    if rng.random() < FLIP:
        rgb, mask = rgb[::-1], mask[::-1]
    gain = rng.uniform(1 - BRIGHTNESS, 1 + BRIGHTNESS)
    return np.clip(rgb.astype(np.float32) * gain, 0, 255).astype(np.uint8), mask


class Wounds(Dataset):
    """Photos of one split with the organisers' masks. Training items are asked for as (epoch, index)."""

    def __init__(self, image_dir, mask_dir, seed=None):
        self.paths = sorted(Path(image_dir).glob("*.jpg"))
        if not self.paths:
            raise FileNotFoundError(f"no .jpg photos in {image_dir}")
        self.mask_dir, self.seed = Path(mask_dir), seed

    def __len__(self):
        return len(self.paths)

    def read(self, i):
        p = self.paths[i]
        rgb, mask = cv2.imread(str(p)), cv2.imread(str(self.mask_dir / (p.stem + ".png")), cv2.IMREAD_GRAYSCALE)
        if rgb is None or mask is None or rgb.shape[:2] != mask.shape:
            raise ValueError(f"photo or mask missing or of different size: {p}")
        return cv2.cvtColor(rgb, cv2.COLOR_BGR2RGB), mask

    def __getitem__(self, key):
        epoch, i = key if self.seed is not None else (None, key)
        rgb, mask = self.read(i)
        if self.seed is not None:
            rgb, mask = augment(rgb, mask, np.random.default_rng([self.seed, epoch, i]))
        return to_tensor(rgb), torch.from_numpy((mask > THRESHOLD).astype(np.float32))[None]


class EpochBatches:
    """Shuffled (epoch, index) batches; the order depends only on the seed and the epoch."""

    def __init__(self, n, batch, seed):
        self.n, self.batch, self.seed, self.epoch = n, batch, seed, 0

    def __len__(self):
        return math.ceil(self.n / self.batch)

    def __iter__(self):
        order = np.random.default_rng([self.seed, self.epoch, 2**31]).permutation(self.n)
        for k in range(0, self.n, self.batch):
            yield [(self.epoch, int(i)) for i in order[k:k + self.batch]]


def bce_dice(logits, target):
    """Binary cross-entropy plus (1 - soft Dice), the Dice taken per photo and averaged."""
    p = torch.sigmoid(logits)
    inter, total = (p * target).sum((1, 2, 3)), p.sum((1, 2, 3)) + target.sum((1, 2, 3))
    return F.binary_cross_entropy_with_logits(logits, target) + (1 - (2 * inter + 1) / (total + 1)).mean()


@torch.no_grad()
def validate(model, loader, device):
    """Mean per-photo Dice at threshold 0.5, with the scorer used for YOLO."""
    model.eval()
    scores = []
    for x, y in loader:
        pred = (model(x.to(device)) > 0).cpu().numpy()[:, 0]             # logit > 0 is probability > 0.5
        scores += [dice_iou(p, g)[0] for p, g in zip(pred, y.numpy()[:, 0] > 0.5)]
    return float(np.mean(scores))


def save(obj, path):
    """Write to a side file first, so a stop in the middle never leaves a broken checkpoint."""
    tmp = Path(str(path) + ".tmp")
    torch.save(obj, tmp)
    os.replace(tmp, path)


def one_thread(_):
    cv2.setNumThreads(0)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--images", required=True, help="folder with train/ and val/ photos (yolo_dfuc/images)")
    ap.add_argument("--dfuc-train", required=True)
    ap.add_argument("--arch", choices=ARCHS, required=True)
    ap.add_argument("--base", type=int, default=64, help="first-level channels of the plain U-Net")
    ap.add_argument("--name", required=True)
    ap.add_argument("--project", default="runs", help="keep outside the git repository")
    ap.add_argument("--epochs", type=int, default=100)
    ap.add_argument("--batch", type=int, default=8)
    ap.add_argument("--lr", type=float, default=3e-4)
    ap.add_argument("--seed", type=int, default=0)
    ap.add_argument("--workers", type=int, default=2)
    ap.add_argument("--device", default=None)
    ap.add_argument("--stop-after", type=int, default=None, help="stop after this many epochs of the schedule (timing)")
    ap.add_argument("--max-hours", type=float, default=math.inf, help="stop cleanly after this long, to continue with --resume")
    ap.add_argument("--resume", action="store_true")
    a = ap.parse_args(argv)

    device = a.device or ("cuda" if torch.cuda.is_available() else "mps" if torch.backends.mps.is_available() else "cpu")
    out = Path(a.project) / a.name
    out.mkdir(parents=True, exist_ok=a.resume)                            # never overwrite an earlier run
    torch.manual_seed(a.seed)
    masks = Path(a.dfuc_train) / "DFUC2022_train_masks"
    train, val = Wounds(Path(a.images) / "train", masks, a.seed), Wounds(Path(a.images) / "val", masks)
    batches = EpochBatches(len(train), a.batch, a.seed)
    kw = dict(num_workers=a.workers, worker_init_fn=one_thread, persistent_workers=a.workers > 0)
    train_loader, val_loader = DataLoader(train, batch_sampler=batches, **kw), DataLoader(val, batch_size=a.batch, **kw)
    model = build_model(a.arch, pretrained=not a.resume, base=a.base).to(device)
    opt = torch.optim.Adam(model.parameters(), lr=a.lr)
    sched = torch.optim.lr_scheduler.CosineAnnealingLR(opt, T_max=a.epochs * len(batches))
    start, best, spent = 0, -1.0, 0.0
    if a.resume:
        ck = torch.load(out / "last.pt", map_location=device, weights_only=True)
        model.load_state_dict(ck["model"]), opt.load_state_dict(ck["opt"]), sched.load_state_dict(ck["sched"])
        start, best, spent = ck["epoch"], ck["best"], ck["time"]
    else:
        meta = dict(vars(a), device=device, torch=torch.__version__, parameters=sum(p.numel() for p in model.parameters()),
                    train_photos=len(train), val_photos=len(val))
        (out / "args.json").write_text(json.dumps(meta, indent=1) + "\n")
        (out / "results.csv").write_text("epoch,time,train_loss,val_dice,lr\n")

    session, t0 = time.time(), time.time() - spent
    for epoch in range(start, min(a.epochs, a.stop_after or a.epochs)):
        model.train()
        batches.epoch, total = epoch, 0.0
        for x, y in train_loader:
            opt.zero_grad(set_to_none=True)
            loss = bce_dice(model(x.to(device)), y.to(device))
            loss.backward()
            opt.step()
            sched.step()
            total += loss.item() * len(x)
        if not math.isfinite(total):
            raise RuntimeError(f"the loss is not finite in epoch {epoch + 1}")
        dice = validate(model, val_loader, device)
        if dice > best:
            best = dice
            save(dict(model=model.state_dict(), arch=a.arch, base=a.base, epoch=epoch + 1, val_dice=dice), out / "best.pt")
        save(dict(model=model.state_dict(), opt=opt.state_dict(), sched=sched.state_dict(), epoch=epoch + 1, best=best,
                  time=time.time() - t0), out / "last.pt")
        with open(out / "results.csv", "a", newline="") as f:
            csv.writer(f).writerow([epoch + 1, round(time.time() - t0, 1), round(total / len(train), 5), round(dice, 5),
                                    f"{sched.get_last_lr()[0]:.3g}"])
        print(f"epoch {epoch + 1}/{a.epochs}  loss {total / len(train):.4f}  val Dice {dice:.4f}  best {best:.4f}  "
              f"{(time.time() - t0) / 60:.1f} min", flush=True)
        if time.time() - session > a.max_hours * 3600:
            print("time limit reached, continue with --resume")
            break
    print("saved to", out)


if __name__ == "__main__":
    main()
