import contextlib
import io
import json
import os
import sys
import tempfile
import types
import unittest
from unittest import mock

import cv2
import numpy as np

import common  # noqa: F401
import eval_seg as E


class Tensor:
    """Stands in for a torch tensor: .cpu().numpy()."""
    def __init__(self, a):
        self.a = a

    def cpu(self):
        return self

    def numpy(self):
        return self.a


def fake_result(masks=None, conf=None):
    r = types.SimpleNamespace(masks=None, boxes=None)
    if masks is not None:
        r.masks = types.SimpleNamespace(data=Tensor(np.asarray(masks, np.float32)))
        r.boxes = types.SimpleNamespace(conf=Tensor(np.asarray(conf, np.float32)))
    return r


def square(h, w, y, x, s):
    m = np.zeros((h, w), bool)
    m[y:y + s, x:x + s] = True
    return m


class MetricsTest(unittest.TestCase):
    def test_dice_and_iou_of_known_overlaps(self):
        a = square(40, 40, 0, 0, 10)
        self.assertEqual(E.dice_iou(a, a), (1.0, 1.0))
        self.assertEqual(E.dice_iou(a, square(40, 40, 20, 20, 10)), (0.0, 0.0))
        d, j = E.dice_iou(a, square(40, 40, 0, 5, 10))                     # half overlap: 50 shared of 100 + 100
        self.assertAlmostEqual(d, 0.5)
        self.assertAlmostEqual(j, 1 / 3)

    def test_two_empty_masks_count_as_perfect_and_one_empty_as_zero(self):
        e = np.zeros((10, 10), bool)
        self.assertEqual(E.dice_iou(e, e), (1.0, 1.0))
        self.assertEqual(E.dice_iou(e, square(10, 10, 0, 0, 3)), (0.0, 0.0))

    def test_bootstrap_interval(self):
        lo0, hi0 = E.bootstrap_ci(np.full(50, 0.7))
        self.assertAlmostEqual(lo0, 0.7)
        self.assertAlmostEqual(hi0, 0.7)
        v = np.random.default_rng(0).uniform(0, 1, 200)
        lo, hi = E.bootstrap_ci(v)
        self.assertLess(lo, v.mean())
        self.assertGreater(hi, v.mean())
        self.assertEqual(E.bootstrap_ci(v), E.bootstrap_ci(v))             # same seed, same answer


class ScoreTest(unittest.TestCase):
    def setUp(self):
        self.gt = square(40, 40, 5, 5, 10)
        self.hit = self.gt.copy()
        self.other = square(40, 40, 25, 25, 8)
        self.records = [("a", self.gt, np.stack([self.hit, self.other]), np.array([0.9, 0.3])),
                        ("b", self.gt, np.zeros((0, 40, 40), bool), np.zeros(0))]

    def test_instances_above_the_threshold_are_merged_into_one_mask(self):
        low = E.score(self.records, 0.25)
        high = E.score(self.records, 0.5)
        self.assertEqual(low[0]["n_pred"], 2)
        self.assertEqual(low[0]["pred_px"], 100 + 64)
        self.assertEqual(high[0]["n_pred"], 1)
        self.assertEqual(high[0]["dice"], 1.0)
        self.assertEqual(low[0]["inter"], 100)

    def test_an_image_without_detection_scores_zero(self):
        row = E.score(self.records, 0.25)[1]
        self.assertEqual((row["dice"], row["pred_px"], row["n_pred"], row["gt_px"]), (0.0, 0, 0, 100))

    def test_summary_counts_missed_images_and_wound_size_groups(self):
        sizes = [500, 2000, 5000, 20000]                                    # one wound in each size group
        rows = [dict(id=str(i), dice=d, iou=d, gt_px=g, pred_px=p, inter=int(g * d)) for i, (g, d, p) in
                enumerate(zip(sizes, [0.9, 0.8, 0.0, 0.5], [500, 2000, 0, 15000]))]
        s = E.summarise(rows)
        self.assertEqual(s["images"], 4)
        self.assertEqual(s["images_missed"], 1)
        self.assertEqual(s["images_dice_below_0_5"], 1)
        self.assertAlmostEqual(s["mean_dice"], (0.9 + 0.8 + 0 + 0.5) / 4)
        self.assertEqual({k: v["images"] for k, v in s["mean_dice_by_wound_size_quartile"].items()}, {"Q1": 1, "Q2": 1, "Q3": 1, "Q4": 1})
        self.assertAlmostEqual(s["mean_dice_by_wound_size_quartile"]["Q3"]["mean_dice"], 0.0)
        lo, hi = s["dice_ci95"]
        self.assertLessEqual(lo, s["mean_dice"])
        self.assertGreaterEqual(hi, s["mean_dice"])


class PostProcessTest(unittest.TestCase):
    def setUp(self):
        self.a = square(40, 40, 5, 5, 10)                       # best instance, 100 px
        self.b = square(40, 40, 25, 25, 8)                      # weaker instance, 64 px
        self.c = square(40, 40, 25, 5, 6)                       # weakest, 36 px
        self.inst = np.stack([self.b, self.a, self.c])
        self.conf = np.array([0.6, 0.9, 0.3])

    def test_select_keeps_everything_above_the_threshold_by_default_like_score_did(self):
        kept = E.select_instances(self.inst, self.conf, 0.25)
        self.assertEqual(len(kept), 3)

    def test_top_k_keeps_only_the_most_confident_instances(self):
        kept = E.select_instances(self.inst, self.conf, 0.25, top_k=1)
        self.assertEqual(len(kept), 1)
        self.assertTrue(np.array_equal(kept[0], self.a))
        self.assertEqual(len(E.select_instances(self.inst, self.conf, 0.25, top_k=2)), 2)

    def test_threshold_still_applies_before_top_k(self):
        self.assertEqual(len(E.select_instances(self.inst, self.conf, 0.95, top_k=2)), 0)

    def test_relative_confidence_drops_instances_far_below_the_best_one(self):
        kept = E.select_instances(self.inst, self.conf, 0.25, rel=0.5)           # keeps 0.9 and 0.6, drops 0.3
        self.assertEqual(len(kept), 2)

    def test_no_instances_gives_no_instances(self):
        self.assertEqual(len(E.select_instances(np.zeros((0, 40, 40), bool), np.zeros(0), 0.25, top_k=1)), 0)

    def test_fill_holes_closes_a_hole_inside_a_wound_but_not_a_notch_open_to_the_outside(self):
        m = square(40, 40, 5, 5, 20)
        m[8:12, 8:12] = False                                                     # closed hole, 16 px
        m[5:12, 18:20] = False                                                    # notch from the top edge, 14 px, open
        out = E.clean_mask(m, fill_holes=True)
        self.assertTrue(out[9, 9])                                                # hole filled
        self.assertFalse(out[6, 18])                                              # notch still open
        self.assertEqual(int(out.sum()), 400 - 14)
        self.assertEqual(int(E.clean_mask(m, fill_holes=False).sum()), 400 - 14 - 16)

    def test_min_area_drops_small_blobs_but_never_the_whole_mask(self):
        m = square(40, 40, 5, 5, 10) | square(40, 40, 30, 30, 2)
        out = E.clean_mask(m, min_area=20)
        self.assertEqual(int(out.sum()), 100)
        tiny = square(40, 40, 5, 5, 3)
        self.assertEqual(int(E.clean_mask(tiny, min_area=50).sum()), 9)           # last blob is kept

    def test_score_with_top_k_changes_only_what_was_asked(self):
        gt = square(40, 40, 5, 5, 10)
        records = [("a", gt, np.stack([gt, self.b]), np.array([0.9, 0.8]))]
        base = E.score(records, 0.25)[0]
        top1 = E.score(records, 0.25, top_k=1)[0]
        self.assertEqual(base["pred_px"], 164)
        self.assertEqual(top1["pred_px"], 100)
        self.assertEqual(top1["dice"], 1.0)

    def test_paired_bootstrap_of_identical_scores_is_zero_and_of_a_shift_is_that_shift(self):
        a = np.random.default_rng(1).uniform(0, 1, 100)
        d, lo, hi = E.paired_bootstrap_diff(a, a)
        self.assertEqual((d, lo, hi), (0.0, 0.0, 0.0))
        d, lo, hi = E.paired_bootstrap_diff(a + 0.05, a)
        self.assertAlmostEqual(d, 0.05)
        self.assertAlmostEqual(lo, 0.05)
        self.assertAlmostEqual(hi, 0.05)

    def test_paired_bootstrap_needs_same_length(self):
        with self.assertRaises(ValueError):
            E.paired_bootstrap_diff(np.zeros(3), np.zeros(4))


class CollectTest(unittest.TestCase):
    def make_dir(self, n, h=40, w=40):
        d = tempfile.mkdtemp()
        paths = []
        for i in range(n):
            cv2.imwrite(os.path.join(d, f"{i}.png"), (square(h, w, 5, 5, 10) * 255).astype(np.uint8))
            paths.append(dict(id=str(i), image="unused", mask=os.path.join(d, f"{i}.png")))
        return paths

    def test_predicts_in_chunks_of_50_and_reads_the_ground_truth_at_127(self):
        paths = self.make_dir(120)
        model = mock.Mock()
        model.predict.side_effect = lambda imgs, **kw: [fake_result(np.stack([square(40, 40, 5, 5, 10)]), [0.9]) for _ in imgs]
        out = E.collect(model, paths, "cpu", 640)
        self.assertEqual(model.predict.call_count, 3)                       # 50 + 50 + 20
        self.assertEqual([len(c.args[0]) for c in model.predict.call_args_list], [50, 50, 20])
        self.assertEqual(len(out), 120)
        self.assertEqual(int(out[0][1].sum()), 100)
        self.assertEqual(model.predict.call_args.kwargs["conf"], 0.01)       # lowest useful threshold, filtered later

    def test_too_few_predictions_stop_the_run(self):
        model = mock.Mock()
        model.predict.side_effect = lambda imgs, **kw: [fake_result()]       # the Ultralytics list-length bug returned fewer
        with self.assertRaises(AssertionError):
            E.collect(model, self.make_dir(5), "cpu", 640)

    def test_predicts_with_the_head_the_phone_runs(self):
        # YOLO26 has an end-to-end head that skips NMS; the phone model is exported without it (Ultralytics default
        # nms=None) and runs NMS in Dart. Scoring must use the same head, so nms is never passed and a run that ends up
        # on the end-to-end head is refused.
        paths = self.make_dir(3)
        model = mock.Mock()
        model.predict.side_effect = lambda imgs, **kw: [fake_result(np.stack([square(40, 40, 5, 5, 10)]), [0.9]) for _ in imgs]
        model.predictor.model.end2end = False
        E.collect(model, paths, "cpu", 640)
        self.assertNotIn("nms", model.predict.call_args.kwargs)
        model.predictor.model.end2end = True
        with self.assertRaises(RuntimeError):
            E.collect(model, paths, "cpu", 640)

    def test_a_model_that_finds_nothing_is_refused(self):
        model = mock.Mock()
        model.predict.side_effect = lambda imgs, **kw: [fake_result() for _ in imgs]
        with self.assertRaises(RuntimeError):
            E.collect(model, self.make_dir(10), "cpu", 640)


class MainTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.mkdtemp()
        self.split = os.path.join(self.tmp, "split")
        self.masks = os.path.join(self.tmp, "DFUC2022_train_masks")
        os.makedirs(self.split)
        os.makedirs(self.masks)
        for i in range(6):
            cv2.imwrite(os.path.join(self.split, f"{i}.jpg"), np.zeros((40, 40, 3), np.uint8))
            cv2.imwrite(os.path.join(self.masks, f"{i}.png"), (square(40, 40, 5, 5, 10) * 255).astype(np.uint8))
        self.weights = os.path.join(self.tmp, "w.pt")
        with open(self.weights, "wb") as f:
            f.write(b"fake weights")

    class FakeYOLO:
        def __init__(self, w):
            pass

        def predict(self, imgs, **kw):
            gt = square(40, 40, 5, 5, 10)
            return [fake_result(np.stack([gt, square(40, 40, 30, 30, 5)]), [0.8, 0.12]) for _ in imgs]

    def run_main(self, *extra):
        argv = ["eval_seg.py", "--weights", self.weights, "--split-dir", self.split, "--dfuc-train", self.tmp, "--device", "cpu", *extra]
        out = io.StringIO()
        with mock.patch.object(sys, "argv", argv), mock.patch.object(E, "YOLO", self.FakeYOLO), contextlib.redirect_stdout(out):
            E.main()
        return out.getvalue()

    def test_sweep_prints_a_table_and_the_best_threshold(self):
        text = self.run_main("--sweep")
        self.assertIn("best confidence threshold on this split:", text)
        self.assertIn("0.05", text)
        best = float(text.strip().splitlines()[-1].split(":")[1])
        self.assertGreaterEqual(best, 0.15)                                  # at 0.05 and 0.1 the 0.12 false instance hurts

    def test_scoring_run_writes_a_summary_and_per_image_results(self):
        out_file = os.path.join(self.tmp, "out.json")
        self.run_main("--conf", "0.25", "--out", out_file)
        with open(out_file) as f:
            data = json.load(f)
        self.assertEqual(sorted(data), ["per_image", "summary"])
        self.assertEqual(len(data["per_image"]), 6)
        self.assertEqual(data["summary"]["mean_dice"], 1.0)
        self.assertEqual(data["summary"]["conf"], 0.25)
        self.assertEqual(len(data["summary"]["weights_sha256"]), 16)

    def test_sweep_post_compares_each_variant_with_the_plain_run_on_the_same_images(self):
        text = self.run_main("--conf", "0.05", "--sweep-post")
        self.assertIn("variant", text)
        rows = {l.split()[0]: l for l in text.splitlines() if l.split() and l.split()[0] in ("plain", "top1", "top2", "rel0.5", "fill", "min20")}
        self.assertEqual(set(rows), {"plain", "top1", "top2", "rel0.5", "fill", "min20"})
        plain = float(rows["plain"].split()[1])
        top1 = float(rows["top1"].split()[1])
        self.assertLess(plain, 1.0)                                          # the 0.12 false instance is merged in
        self.assertEqual(top1, 1.0)                                          # keeping only the best instance removes it
        self.assertGreater(float(rows["top1"].split()[2]), 0.0)              # paired difference vs plain is positive

    def test_scoring_run_can_apply_top_k(self):
        out_file = os.path.join(self.tmp, "out2.json")
        self.run_main("--conf", "0.05", "--top-k", "1", "--out", out_file)
        data = json.load(open(out_file))
        self.assertEqual(data["summary"]["mean_dice"], 1.0)
        self.assertEqual(data["summary"]["top_k"], 1)

    def test_neither_conf_nor_sweep_is_an_error(self):
        with mock.patch.object(sys, "argv", ["eval_seg.py", "--weights", self.weights, "--split-dir", self.split, "--dfuc-train", self.tmp]):
            with self.assertRaises(SystemExit):
                with contextlib.redirect_stderr(io.StringIO()):
                    E.main()


if __name__ == "__main__":
    unittest.main()
