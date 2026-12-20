import contextlib
import csv
import io
import json
import tempfile
import unittest
from pathlib import Path

import cv2
import numpy as np
import torch

import common  # noqa: F401
import eval_unet as EU
import train_unet as TU
import unet_model as UM


def make_data(root, n_train=6, n_val=3):
    """Made-up 64 x 48 photos with a red disc, in the folder layout of the real split."""
    rng, root = np.random.default_rng(0), Path(root)
    (root / "dfuc" / "DFUC2022_train_masks").mkdir(parents=True)
    k = 0
    for split, n in (("train", n_train), ("val", n_val), ("test", 2)):
        (root / "images" / split).mkdir(parents=True)
        for _ in range(n):
            c, r, k = (int(rng.integers(15, 49)), int(rng.integers(15, 33))), int(rng.integers(5, 12)), k + 1
            img, mask = np.full((48, 64, 3), 170, np.uint8), np.zeros((48, 64), np.uint8)
            cv2.circle(img, c, r, (30, 30, 160), -1)
            cv2.circle(mask, c, r, 255, -1)
            cv2.imwrite(str(root / "images" / split / f"{k}.jpg"), img)
            cv2.imwrite(str(root / "dfuc" / "DFUC2022_train_masks" / f"{k}.png"), mask)
    return ["--images", str(root / "images"), "--dfuc-train", str(root / "dfuc"), "--project", str(root / "runs")]


def quiet(f, *a):
    with contextlib.redirect_stdout(io.StringIO()) as s:
        f(*a)
    return s.getvalue()


class ModelTest(unittest.TestCase):
    def test_the_plain_u_net_has_the_published_channels_and_returns_one_logit_per_pixel(self):
        m = UM.build_model("plain")
        self.assertEqual([b[0].out_channels for b in m.down], [64, 128, 256, 512, 1024])
        self.assertAlmostEqual(sum(p.numel() for p in m.parameters()) / 1e6, 31.04, delta=0.05)
        self.assertEqual(UM.build_model("plain", base=4)(torch.zeros(2, 3, 48, 64)).shape, (2, 1, 48, 64))
        with self.assertRaises(ValueError):
            UM.build_model("other")


class DataTest(unittest.TestCase):
    def test_photo_and_mask_move_together_and_the_change_repeats_for_the_same_photo_and_epoch(self):
        mask = np.zeros((240, 320), np.uint8)
        cv2.rectangle(mask, (120, 90), (200, 150), 255, -1)
        for k in range(20):
            rgb, m = TU.augment(np.repeat(mask[..., None], 3, 2), mask, np.random.default_rng(k))
            inside = cv2.erode((m > 127).astype(np.uint8), np.ones((5, 5))) > 0
            self.assertGreater(rgb[..., 0][inside].min(), 200)           # white stays under the moved mask
            again = TU.augment(np.repeat(mask[..., None], 3, 2), mask, np.random.default_rng(k))
            self.assertTrue(np.array_equal(rgb, again[0]) and np.array_equal(m, again[1]))

    def test_every_photo_is_used_once_per_epoch_in_an_order_that_changes(self):
        b = TU.EpochBatches(11, 4, seed=0)
        first = [i for part in b for _, i in part]
        b.epoch = 1
        second = [i for part in b for _, i in part]
        self.assertEqual(sorted(first), list(range(11)))
        self.assertEqual(sorted(second), list(range(11)))
        self.assertNotEqual(first, second)

    def test_the_loss_is_near_zero_for_a_perfect_mask_and_large_for_the_opposite(self):
        y = torch.zeros(1, 1, 20, 20)
        y[..., 5:15, 5:15] = 1
        self.assertLess(TU.bce_dice(40 * (y - 0.5), y).item(), 1e-4)
        self.assertGreater(TU.bce_dice(-40 * (y - 0.5), y).item(), 5)


class RunTest(unittest.TestCase):
    def test_a_stopped_run_continues_exactly_as_if_it_had_not_been_stopped(self):
        with tempfile.TemporaryDirectory() as d:
            args = make_data(d) + ["--arch", "plain", "--base", "4", "--epochs", "3", "--batch", "2", "--workers", "0", "--device", "cpu"]
            quiet(TU.main, args + ["--name", "whole"])
            quiet(TU.main, args + ["--name", "parts", "--stop-after", "1"])
            quiet(TU.main, args + ["--name", "parts", "--resume", "--max-hours", "0"])      # one more epoch, then the limit
            self.assertEqual(len((Path(d) / "runs/parts/results.csv").read_text().splitlines()), 3)
            quiet(TU.main, args + ["--name", "parts", "--resume"])
            runs = Path(d) / "runs"
            a, b = (torch.load(runs / n / "last.pt", weights_only=True) for n in ("whole", "parts"))
            self.assertTrue(all(torch.equal(a["model"][k], b["model"][k]) for k in a["model"]))
            rows = [[r[c] for c in ("epoch", "train_loss", "val_dice")] for n in ("whole", "parts")
                    for r in csv.DictReader((runs / n / "results.csv").read_text().splitlines())]
            self.assertEqual(rows[:3], rows[3:])
            with self.assertRaises(FileExistsError):                       # an earlier run is never overwritten
                quiet(TU.main, args + ["--name", "whole"])

    def test_scoring_uses_the_yolo_scorer_and_refuses_to_choose_a_threshold_on_test(self):
        with tempfile.TemporaryDirectory() as d:
            args = make_data(d) + ["--arch", "plain", "--base", "4", "--epochs", "1", "--workers", "0", "--device", "cpu"]
            quiet(TU.main, args + ["--name", "r"])
            base = ["--weights", f"{d}/runs/r/best.pt", "--dfuc-train", f"{d}/dfuc", "--device", "cpu"]
            self.assertIn("best threshold", quiet(EU.main, base + ["--split-dir", f"{d}/images/val", "--sweep"]))
            quiet(EU.main, base + ["--split-dir", f"{d}/images/test", "--threshold", "0.5", "--out", f"{d}/t.json"])
            r = json.loads(Path(f"{d}/t.json").read_text())
            self.assertEqual((r["summary"]["images"], len(r["per_image"])), (2, 2))
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                EU.main(base + ["--split-dir", f"{d}/images/test", "--sweep"])

    def test_a_perfect_probability_map_scores_one_and_an_empty_one_counts_as_missed(self):
        gt = np.zeros((20, 20), bool)
        gt[5:12, 5:12] = True
        rows = EU.rows_at([("a", gt, gt.astype(float)), ("b", gt, np.zeros((20, 20)))], 0.5)
        self.assertEqual([r["dice"] for r in rows], [1.0, 0.0])
        self.assertEqual(rows[1]["pred_px"], 0)


if __name__ == "__main__":
    unittest.main()
