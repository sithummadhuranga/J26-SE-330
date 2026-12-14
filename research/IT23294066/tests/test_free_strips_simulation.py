import json
import os
import tempfile
import unittest

import numpy as np

import common  # noqa: F401
import free_strips_simulation as FS
import layout_simulation as LS
import reference_layouts as RL


class FreeStripsSimulationTest(unittest.TestCase):
    def test_settings_are_those_of_the_first_experiment(self):
        self.assertEqual((FS.TILTS, FS.AREAS, FS.SIGMAS), (LS.TILTS, LS.AREAS, LS.SIGMAS))

    def test_without_noise_both_fits_measure_every_layout_exactly(self):
        for layout in RL.LAYOUTS:
            for fit in FS.FITS:
                errs, failed = FS.errors_pct(layout, 400.0, 30.0, 0.0, False, fit, 10, np.random.default_rng(0))
                self.assertLess(np.abs(errs).max(), 1e-7, (layout, fit))   # percent
                self.assertEqual(failed, 0)

    def test_both_fits_see_the_same_noise_so_a_one_piece_layout_gives_the_same_errors(self):
        a, _ = FS.errors_pct("sticker50", 400.0, 20.0, 1.3, False, "ml_rigid", 40, np.random.default_rng(7))
        b, _ = FS.errors_pct("sticker50", 400.0, 20.0, 1.3, False, "ml_free", 40, np.random.default_rng(7))
        self.assertTrue(np.allclose(a, b, rtol=0, atol=1e-9))

    def test_freeing_the_strips_can_only_lose_information(self):
        rigid, _ = FS.errors_pct("strips12", 400.0, 20.0, 1.3, False, "ml_rigid", 400, np.random.default_rng(1))
        free, _ = FS.errors_pct("strips12", 400.0, 20.0, 1.3, False, "ml_free", 400, np.random.default_rng(1))
        self.assertGreaterEqual(np.percentile(np.abs(free), 95), np.percentile(np.abs(rigid), 95))

    def test_the_decision_follows_the_written_rule(self):
        def cell(p95):
            return {"p95_abs": p95}
        ok = {t: {FS.CANDIDATE: cell(1.0), FS.REFERENCE: cell(1.0)} for t in FS.TILTS}
        self.assertTrue(FS.goes_forward(ok))
        bad = {t: dict(v) for t, v in ok.items()}
        bad[10.0] = {FS.CANDIDATE: cell(1.2), FS.REFERENCE: cell(1.0)}
        self.assertFalse(FS.goes_forward(bad))

    def test_main_writes_every_setting_with_its_fit_and_convergence_and_the_decision(self):
        out = os.path.join(tempfile.mkdtemp(), "r.json")
        FS.main(["--out", out, "--trials", "5"])
        r = json.load(open(out))
        self.assertIn("goes_forward", r["decision"])
        keys = {(c["area_mm2"], c["sigma_px"], c["scaled"], c["tilt_deg"], c["layout"], c["fit"]) for c in r["cells"]}
        self.assertEqual(len(keys), len(FS.AREAS) * len(FS.SIGMAS) * 2 * len(FS.TILTS) * len(RL.LAYOUTS) * len(FS.FITS))
        self.assertTrue(all("not_converged" in c for c in r["cells"]))


if __name__ == "__main__":
    unittest.main()
