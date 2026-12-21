"""Plan/statistics tests plus an optional CPU training smoke test."""

import contextlib
import io
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import numpy as np

import data_efficiency_utils as utils
import TrainDataEfficiencyComparison as runner


def synthetic_records(root, per_class=20, windows=2):
    return [{"path": root / f"fold{s % 4 + 1}" / label / f"s{s}_w{w}.wav",
             "source_id": f"{label}:{s}", "label": label, "fold": f"fold{s % 4 + 1}"}
            for label in ("other", "siren") for s in range(per_class) for w in range(windows)]


class PlanAndStatisticsTests(unittest.TestCase):
    def test_nested_stratified_complete_windows_and_reproducible(self):
        records = synthetic_records(Path("virtual"))
        subsets = utils.nested_subsets(records, 42)
        self.assertEqual(subsets, utils.nested_subsets(records, 42))
        self.assertNotEqual(subsets[25], utils.nested_subsets(records, 43)[25])
        previous = set()
        for percent, selected in subsets.items():
            sources = {r["source_id"] for r in selected}
            self.assertTrue(previous <= sources)
            self.assertEqual(utils.source_counts(selected), {"other": percent // 5, "siren": percent // 5})
            self.assertEqual(len(selected), 2 * len(sources))
            previous = sources
        self.assertEqual(subsets[100], records)

    def test_source_cannot_have_two_classes(self):
        records = synthetic_records(Path("virtual"))
        records[0]["source_id"] = records[-1]["source_id"]
        with self.assertRaises(ValueError):
            utils.nested_subsets(records, 42)

    def test_seeds_and_full_training_membership(self):
        plan = utils.make_plan(synthetic_records(Path("virtual")), 5, 42)
        self.assertEqual([p["subset_seed"] for p in plan], [42, 43, 44, 45, 46])
        self.assertEqual([p["training_seed"] for p in plan], [10042, 10043, 10044, 10045, 10046])
        self.assertTrue(all(p["subsets"][100] == plan[0]["subsets"][100] for p in plan))

    def test_false_alarm_rate_is_not_false_discovery_rate(self):
        y = np.array([0, 0, 0, 0, 1, 1])
        p = np.array([[.9, .1], [.8, .2], [.1, .9], [.2, .8], [.1, .9], [.9, .1]])
        scores = utils.binary_metrics(y, p)
        self.assertEqual((scores["tn"], scores["fp"], scores["fn"], scores["tp"]), (2, 2, 1, 1))
        self.assertEqual(scores["false_alarm_rate"], .5)
        self.assertEqual(scores["siren_recall"], .5)
        self.assertAlmostEqual(scores["siren_precision"], 1 / 3)
        with self.assertRaises(ValueError):
            utils.binary_metrics(y, p * np.nan)

    def test_aggregation_and_paired_difference_of_gains(self):
        rows = []
        for repeat in range(1, 6):
            for model, low, gain in (("crnn", .70, .12), ("yamnet", .80, .05)):
                for percent in (25, 50, 75, 100):
                    accuracy = low + repeat * .001 + gain * (percent - 25) / 75
                    rows.append({"repeat": repeat, "model": model, "train_percent": percent,
                                 "train_sources": percent, "train_windows": percent + repeat,
                                 "accuracy": accuracy, "siren_recall": accuracy - .05,
                                 "false_alarm_rate": 1 - accuracy, "macro_f1": accuracy})
        summary, deltas, paired, gains = utils.aggregate_results(rows)
        self.assertEqual((len(summary), len(deltas), len(paired)), (8, 10, 5))
        self.assertTrue(all(r["n_repeats"] == 5 for r in summary))
        self.assertAlmostEqual(gains["models"]["crnn"]["accuracy"]["mean"], .12)
        self.assertAlmostEqual(gains["difference_in_accuracy_gains"]["mean"], .07)
        self.assertEqual(gains["difference_in_accuracy_gains"]["crnn_larger_count"], 5)
        with tempfile.TemporaryDirectory() as directory:
            utils.plot_summaries(summary, Path(directory))
            self.assertEqual(len(list(Path(directory).glob("*.png"))), 3)
        partial = utils.aggregate_results([rows[0]])
        self.assertEqual(partial[3]["paired_repeats"], 0)
        with self.assertRaises(ValueError):
            utils.aggregate_results(rows + [rows[0]])

    def test_saved_plan_resume_guards_and_tamper_detection(self):
        with tempfile.TemporaryDirectory() as directory:
            data, output = Path(directory) / "data", Path(directory) / "output"
            records = synthetic_records(data)
            splits = {"train": records[:], "validation": [], "test": []}
            plan = utils.make_plan(records, 2, 42)
            with patch.object(runner, "DATA_DIR", data):
                identity = runner.persist_plan(output, {"version": 1}, splits, plan, {}, False)
                self.assertEqual(identity, runner.persist_plan(output, {"version": 1}, splits, plan, {}, True))
                with self.assertRaises(FileExistsError):
                    runner.persist_plan(output, {"version": 1}, splits, plan, {}, False)
                with self.assertRaises(ValueError):
                    runner.persist_plan(output, {"version": 2}, splits, plan, {}, True)
                (output / "plan.json").write_text("changed", encoding="utf-8")
                with self.assertRaises(ValueError):
                    runner.persist_plan(output, {"version": 1}, splits, plan, {}, True)

    def test_changed_audio_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            data, output = Path(directory) / "data", Path(directory) / "results"
            data.mkdir()
            path = data / "clip.wav"
            path.write_bytes(b"first fixture")
            records = [{"path": path}]
            with patch.object(runner, "DATA_DIR", data):
                runner.validate_audio_identity(records, output)
                runner.validate_audio_identity(records, output)
                path.write_bytes(b"changed fixture")
                with self.assertRaises(ValueError):
                    runner.validate_audio_identity(records, output)

    def test_completed_trials_need_all_artifacts(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            job = root / "trials/repeat_01/p025/crnn"
            job.mkdir(parents=True)
            for name in runner.REQUIRED_ARTIFACTS:
                (job / name).touch()
            metrics = {"repeat": 1, "model": "crnn", "train_percent": 25}
            utils.write_json(job / "completed.json", {"protocol_id": "test", "metrics": metrics})
            self.assertEqual(runner.collect_completed(root, "test"), [metrics])
            with self.assertRaises(ValueError):
                runner.collect_completed(root, "other")
            (job / "best.keras").unlink()
            with self.assertRaises(ValueError):
                runner.collect_completed(root, "test")

    def test_changed_feature_cache_is_rejected(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            caches, output = root / "features", root / "results"
            caches.mkdir()
            for i in range(1, 5):
                (caches / f"fold{i}.npz").write_bytes(b"fixture")
            with patch.object(runner, "FEATURES_DIR", caches):
                runner.validate_feature_identity(output)
                runner.validate_feature_identity(output)
                (caches / "fold1.npz").write_bytes(b"changed fixture")
                with self.assertRaises(ValueError):
                    runner.validate_feature_identity(output)

    def test_real_plan_fixed_validation_test_and_source_counts(self):
        if not (runner.DATA_DIR / "manifest.csv").is_file():
            self.skipTest("Real dataset not available")
        records = runner.load_accepted_records(runner.DATA_DIR)
        label_map = runner.build_label_map(records)
        splits, _ = runner.prepare_splits(records, label_map)
        plan = utils.make_plan(splits["train"], 5, 42)
        forbidden = {r["source_id"] for name in ("validation", "test") for r in splits[name]}
        for repeat in plan:
            for selected in repeat["subsets"].values():
                self.assertFalse(forbidden & {r["source_id"] for r in selected})
                self.assertTrue(all(r["fold"] in {"fold1", "fold2", "fold3", "fold4"} for r in selected))
        # Check whole CLI planning flow and its resumability, not just helpers.
        with tempfile.TemporaryDirectory() as directory, contextlib.redirect_stdout(io.StringIO()):
            args = runner.parse_args(["--plan-only", "--result-dir", str(Path(directory) / "plan")])
            runner.run(args)
            runner.run(runner.parse_args(["--plan-only", "--resume", "--result-dir", str(args.result_dir)]))
            payload = json.loads((args.result_dir / "plan.json").read_text())
            self.assertEqual(len(payload), 5)
            self.assertEqual(len(list((args.result_dir / "subsets").rglob("*.csv"))), 20)
            self.assertFalse((args.result_dir / "trials").exists())


@unittest.skipUnless(os.environ.get("DATA_EFFICIENCY_SMOKE") == "1", "Optional TensorFlow CPU smoke test")
class TrainingTests(unittest.TestCase):
    def test_sequence_alignment_stateless_augmentation_and_two_models(self):
        import tensorflow as tf
        tf.config.threading.set_intra_op_parallelism_threads(4)
        tf.config.threading.set_inter_op_parallelism_threads(2)
        import data_efficiency_training as backend

        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            records = synthetic_records(root / "data", per_class=12, windows=1)
            y = np.asarray([int(r["label"] == "siren") for r in records])
            indexes = {"train": np.array(list(range(8)) + list(range(12, 20))),
                       "validation": np.array([8, 9, 20, 21]), "test": np.array([10, 11, 22, 23])}
            rng = np.random.default_rng(42)
            features = {"crnn": rng.normal(size=(24, 128, 32, 1)).astype(np.float32),
                        "yamnet": rng.normal(size=(24, 2, 1024)).astype(np.float32)}
            old = features["crnn"].copy()
            sequence = backend.FeatureSequence(features["crnn"], y, indexes["train"], 8, "crnn", True, 42)
            first = sequence[0]
            np.testing.assert_array_equal(sequence[0][0], first[0])
            np.testing.assert_array_equal(features["crnn"], old)
            plain = backend.FeatureSequence(features["crnn"], y, indexes["test"], 8, "crnn", False, 42)
            np.testing.assert_array_equal(plain[0][0], old[indexes["test"]])
            settings = {"batch_size": 8, "patience": 1, "epochs": {"crnn": 1, "yamnet": 1}}
            for model_name in utils.MODELS:
                output = root / "trials/repeat_01/p100" / model_name
                output.mkdir(parents=True)
                job = {"model": model_name, "repeat": 1, "train_percent": 100, "subset_seed": 42,
                       "training_seed": 10042, "train_sources": 16, "train_windows": 16}
                metrics = backend.fit_trial(model_name, features[model_name], y, indexes, records,
                                            root / "data", output, job, settings)
                self.assertEqual(metrics["best_epoch"], 1)
                self.assertEqual(metrics["total_params"], 2487555 if model_name == "crnn" else 664770)
                cm = np.load(output / "cm.npy")
                self.assertEqual(int(cm.sum()), 4)
                self.assertAlmostEqual(metrics["false_alarm_rate"], cm[0, 1] / cm[0].sum())
                utils.write_json(output / "completed.json", {"protocol_id": "smoke", "metrics": metrics})
            runner.save_summary(root, "smoke")
            self.assertEqual(len(runner.collect_completed(root, "smoke")), 2)
            self.assertTrue((root / "learning_curve_accuracy.png").is_file())


if __name__ == "__main__":
    unittest.main()
