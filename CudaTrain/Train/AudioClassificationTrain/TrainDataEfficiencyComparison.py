"""Paired CRNN vs frozen YAMNet+LSTM learning curves by TRAIN SOURCE count.

Default: 25/50/75/100% x 5 repetitions x 2 models = 40 fresh training runs.
Validation/Test are fixed; Fold5 is never used. See README_DataEfficiency.md.
"""

import argparse
import importlib.metadata
import json
from pathlib import Path

import numpy as np

from ExtractYAMNetFeatures import DATA_DIR, FEATURES_DIR, MODEL_HANDLE, audio_digest
from Without9Fold.TrainTransferLearning_Mix import prepare_splits
from fold_training_utils import build_label_map, load_accepted_records, print_split_summary
from data_efficiency_utils import (
    MODELS, aggregate_results, fingerprint, make_plan, plot_summaries, record_rows,
    serializable_plan, write_csv, write_json,
)


SCRIPT_DIR = Path(__file__).resolve().parent
RESULT_DIR = (SCRIPT_DIR / "../../Result/runs_data_efficiency_crnn_yamnet").resolve()
REQUIRED_ARTIFACTS = ("best.keras", "history.csv", "model_selection.json", "test_metrics.json", "cm.npy", "test_predictions.csv")


def collect_completed(root, protocol_id):
    results = []
    for path in sorted((root / "trials").glob("repeat_*/p*/*/completed.json")):
        completed = json.loads(path.read_text(encoding="utf-8"))
        if completed["protocol_id"] != protocol_id:
            raise ValueError(f"Different protocol in {path}")
        if any(not (path.parent / name).is_file() for name in REQUIRED_ARTIFACTS):
            raise ValueError(f"Completed trial has missing artifacts: {path.parent}")
        results.append(completed["metrics"])
    if len({(r["model"], r["repeat"], r["train_percent"]) for r in results}) != len(results):
        raise ValueError("Duplicate completed trial IDs.")
    return results


def save_summary(root, protocol_id):
    results = collect_completed(root, protocol_id)
    if not results:
        print("[Summary] No completed trials yet.", flush=True)
        return
    summary, deltas, paired, improvements = aggregate_results(results)
    write_csv(root / "trial_metrics.csv", results)
    write_csv(root / "learning_curve_summary.csv", summary)
    write_csv(root / "improvements_25_to_100.csv", deltas,
              ["repeat", "model", "delta_accuracy", "delta_siren_recall", "delta_false_alarm_rate", "delta_macro_f1"])
    write_csv(root / "paired_improvements.csv", paired,
              ["repeat", "delta_accuracy_crnn", "delta_accuracy_yamnet", "difference_in_accuracy_gains"])
    write_json(root / "improvement_summary.json", improvements)
    plot_summaries(summary, root)
    print(f"[Summary] {len(results)} completed training runs; {len(paired)} paired improvement comparisons.", flush=True)


def protocol_for(records, splits, plan, settings):
    files = [Path(__file__), SCRIPT_DIR / "data_efficiency_utils.py", SCRIPT_DIR / "data_efficiency_training.py",
             SCRIPT_DIR / "Without9Fold/TrainCRNN_Mix.py", SCRIPT_DIR / "TrainTransferLearning_4Fold.py",
             SCRIPT_DIR / "ExtractYAMNetFeatures.py", SCRIPT_DIR / "fold_training_utils.py",
             SCRIPT_DIR / "Without9Fold/TrainTransferLearning_Mix.py"]
    return {"schema": 1, "models": list(MODELS), "settings": settings,
            "dataset_manifest_sha256": audio_digest(DATA_DIR / "manifest.csv"),
            "dataset_records_sha256": fingerprint(record_rows(records, DATA_DIR)),
            "fixed_split_sha256": fingerprint([row for name, selected in splits.items()
                                                for row in record_rows(selected, DATA_DIR, name)]),
            "plan_sha256": fingerprint(serializable_plan(plan)), "fold5_used": False,
            "yamnet_handle": MODEL_HANDLE,
            "source_code_sha256": {p.relative_to(SCRIPT_DIR).as_posix(): audio_digest(p) for p in files}}


def persist_plan(root, protocol, splits, plan, origin, resume):
    protocol_id = fingerprint(protocol)
    config_path = root / "experiment_config.json"
    if root.exists() and any(root.iterdir()):
        if not resume:
            raise FileExistsError(f"Results exist: {root}. Use --resume or a NEW --result-dir.")
        if not config_path.is_file():
            raise ValueError("Existing directory has no complete experiment configuration. Use a new directory.")
        old = json.loads(config_path.read_text(encoding="utf-8"))
        if old["protocol_id"] != protocol_id:
            raise ValueError("Protocol/data/code/seed settings changed. Do not mix runs; use a new directory.")
        for relative, digest in old["plan_artifact_sha256"].items():
            path = root / relative
            if not path.is_file() or audio_digest(path) != digest:
                raise ValueError(f"Saved experiment plan was changed or is missing: {path}")
        return protocol_id
    root.mkdir(parents=True, exist_ok=True)
    artifacts = []
    base = root / "fixed_split_manifest.csv"
    write_csv(base, [row for name, selected in splits.items() for row in record_rows(selected, DATA_DIR, name)])
    artifacts.append(base)
    plan_path = root / "plan.json"
    write_json(plan_path, serializable_plan(plan))
    artifacts.append(plan_path)
    for repeat in plan:
        for percent, selected in repeat["subsets"].items():
            path = root / "subsets" / f"repeat_{repeat['repeat']:02d}" / f"train_p{percent:03d}.csv"
            write_csv(path, record_rows(selected, DATA_DIR))
            artifacts.append(path)
    write_json(config_path, {"protocol_id": protocol_id, "protocol": protocol,
                             "data_dir": str(DATA_DIR), "features_dir": str(FEATURES_DIR), "split_origin": origin,
                             "plan_artifact_sha256": {p.relative_to(root).as_posix(): audio_digest(p) for p in artifacts}})
    return protocol_id


def validate_audio_identity(records, root):
    """Detect changed WAV contents before resuming or reusing completed trials."""
    entries = []
    for index, record in enumerate(records, 1):
        entries.append({"relative_path": record["path"].relative_to(DATA_DIR).as_posix(),
                        "sha256": audio_digest(record["path"])})
        if index % 1000 == 0 or index == len(records):
            print(f"[Audio SHA-256] {index}/{len(records)}", flush=True)
    identity = {"n_files": len(entries), "sha256": fingerprint(entries)}
    path = root / "audio_identity.json"
    if path.is_file() and json.loads(path.read_text(encoding="utf-8")) != identity:
        raise ValueError("Audio contents changed. Do not mix this with existing trial results.")
    write_csv(root / "audio_sha256.csv", entries)
    write_json(path, identity)


def validate_feature_identity(root):
    """Do not silently combine trials made from different frozen embeddings."""
    identity = {f"fold{i}.npz": audio_digest(FEATURES_DIR / f"fold{i}.npz") for i in range(1, 5)}
    path = root / "feature_identity.json"
    if path.is_file() and json.loads(path.read_text(encoding="utf-8")) != identity:
        raise ValueError("YAMNet feature caches changed. Use the original caches or a new result directory.")
    write_json(path, identity)


def run(args):
    root = args.result_dir.resolve()
    if args.summarize_only:
        config = json.loads((root / "experiment_config.json").read_text(encoding="utf-8"))
        save_summary(root, config["protocol_id"])
        return
    if root.exists() and any(root.iterdir()) and not args.resume:
        raise FileExistsError(f"Results exist: {root}. Use --resume or a NEW --result-dir.")
    records = load_accepted_records(DATA_DIR)
    label_map = build_label_map(records)
    splits, origin = prepare_splits(records, label_map, args.split_manifest)
    print_split_summary(splits["train"], splits["validation"], splits["test"])
    plan = make_plan(splits["train"], args.repeats, args.seed)
    settings = {"epochs": {"crnn": args.crnn_epochs, "yamnet": args.yamnet_epochs},
                "batch_size": args.batch_size, "patience": args.patience,
                "monitor": "val_loss", "learning_rates": {"crnn": 1e-3, "yamnet": 1e-4},
                "scheduler": None, "class_weights": {"crnn": "subset-balanced; siren multiplied by 0.3", "yamnet": None},
                "crnn_specaugment": {"probability": 0.5, "frequency_max": 12, "time_max": 8},
                "fresh_initialization_per_trial": True, "deterministic_ops": args.deterministic,
                "std_ddof": 0, "prediction_rule": "argmax; other=0, siren=1; no test-set threshold tuning"}
    protocol_id = persist_plan(root, protocol_for(records, splits, plan, settings), splits, plan, origin, args.resume)
    for repeat in serializable_plan(plan):
        print(f"[Plan repeat {repeat['repeat']}] " + ", ".join(
            f"{percent}%={v['n_sources']} sources/{v['n_windows']} windows" for percent, v in repeat["subsets"].items()), flush=True)
    print(f"[Plan] {args.repeats * 8} total runs (2 models x 4 sizes x {args.repeats} repetitions). Fold5 reserved.")
    if args.plan_only:
        print(f"[Plan only] Saved to {root}. No feature extraction, training or Test inference was performed.")
        return
    results = collect_completed(root, protocol_id)
    finished = {(r["repeat"], r["train_percent"], r["model"]) for r in results}
    pending = [(p, percent, model) for p in plan for percent in p["subsets"] for model in args.models
               if (p["repeat"], percent, model) not in finished]
    if not pending:
        save_summary(root, protocol_id)
        return
    needed_models = {model for _, _, model in pending}
    if "yamnet" in needed_models:
        missing = [str(FEATURES_DIR / f"fold{i}.npz") for i in range(1, 5) if not (FEATURES_DIR / f"fold{i}.npz").is_file()]
        if missing:
            raise FileNotFoundError("Run ExtractYAMNetFeatures.py first. Missing caches: " + ", ".join(missing))
        validate_feature_identity(root)
    validate_audio_identity(records, root)
    import tensorflow as tf
    from data_efficiency_training import fit_trial, load_features
    for gpu in tf.config.list_physical_devices("GPU"):
        tf.config.experimental.set_memory_growth(gpu, True)
    if args.deterministic:
        tf.config.experimental.enable_op_determinism()
    print(f"[GPU] {tf.config.list_physical_devices('GPU')}", flush=True)
    versions = {name: importlib.metadata.version(name) for name in ("tensorflow", "keras", "numpy", "scikit-learn", "librosa")}
    env_path = root / "environment.json"
    if env_path.is_file() and json.loads(env_path.read_text(encoding="utf-8")) != versions:
        raise ValueError("Library versions changed since training began. Use the same environment or a new result directory.")
    write_json(env_path, versions)
    features = load_features(records, label_map, needed_models)
    lookup = {r["path"]: i for i, r in enumerate(records)}
    y = np.asarray([label_map[r["label"]] for r in records], dtype=np.int64)
    fixed_indexes = {name: np.asarray([lookup[r["path"]] for r in splits[name]], dtype=np.int64)
                     for name in ("validation", "test")}
    for repeat, percent, model_name in pending:
        selected = repeat["subsets"][percent]
        job = {"model": model_name, "repeat": repeat["repeat"], "train_percent": percent,
               "subset_seed": repeat["subset_seed"], "training_seed": repeat["training_seed"],
               "train_sources": len({r["source_id"] for r in selected}), "train_windows": len(selected)}
        out_dir = root / "trials" / f"repeat_{repeat['repeat']:02d}" / f"p{percent:03d}" / model_name
        out_dir.mkdir(parents=True, exist_ok=True)
        job_path = out_dir / "job_config.json"
        job_config = {"protocol_id": protocol_id, "job": job}
        if job_path.is_file() and json.loads(job_path.read_text(encoding="utf-8")) != job_config:
            raise ValueError(f"Different job configuration: {out_dir}")
        # Interrupted (not completed) trials restart from fresh weights; they do
        # NOT continue optimization from an earlier data fraction or epoch.
        write_json(job_path, job_config)
        indexes = {"train": np.asarray([lookup[r["path"]] for r in selected], dtype=np.int64), **fixed_indexes}
        metrics = fit_trial(model_name, features[model_name], y, indexes, records, DATA_DIR, out_dir, job, settings)
        write_json(out_dir / "completed.json", {"protocol_id": protocol_id, "metrics": metrics})
        save_summary(root, protocol_id)


def parse_args(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--result-dir", type=Path, default=RESULT_DIR)
    parser.add_argument("--split-manifest", type=Path, help="Optional exact saved split; otherwise reuse CRNN holdout split.")
    parser.add_argument("--repeats", type=int, default=5)
    parser.add_argument("--seed", type=int, default=42, help="Train-subset seed base; outer Validation/Test split stays fixed.")
    parser.add_argument("--models", nargs="+", choices=MODELS, default=list(MODELS), help="Execute only selected models; plans always include both.")
    parser.add_argument("--crnn-epochs", type=int, default=50)
    parser.add_argument("--yamnet-epochs", type=int, default=100)
    parser.add_argument("--batch-size", type=int, default=32)
    parser.add_argument("--patience", type=int, default=5)
    parser.add_argument("--resume", action="store_true")
    parser.add_argument("--plan-only", action="store_true")
    parser.add_argument("--summarize-only", action="store_true")
    parser.add_argument("--deterministic", action="store_true", help="Enable TF deterministic ops; may be slower or unsupported on some devices.")
    args = parser.parse_args(argv)
    if min(args.repeats, args.crnn_epochs, args.yamnet_epochs, args.batch_size, args.patience) < 1 or args.seed < 0:
        parser.error("Counts must be positive and seed nonnegative.")
    if args.seed + args.repeats + 10000 >= 2**32:
        parser.error("Seed range is too large.")
    if args.plan_only and args.summarize_only:
        parser.error("--plan-only and --summarize-only are mutually exclusive.")
    args.models = list(dict.fromkeys(args.models))
    return args


if __name__ == "__main__":
    run(parse_args())
