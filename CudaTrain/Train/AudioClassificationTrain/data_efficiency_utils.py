"""Planning and statistics for source-level, paired data-efficiency experiments."""

import csv
import hashlib
import json
import math
from pathlib import Path

import numpy as np


FRACTIONS = (0.25, 0.5, 0.75, 1.0)
MODELS = ("crnn", "yamnet")
METRICS = ("accuracy", "siren_recall", "false_alarm_rate", "macro_f1")


def fingerprint(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False).encode()).hexdigest()


def write_json(path, value):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    with temporary.open("w", encoding="utf-8") as file:
        json.dump(value, file, ensure_ascii=False, indent=2, allow_nan=False)
    temporary.replace(path)


def write_csv(path, rows, fields=None):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix(path.suffix + ".tmp")
    with temporary.open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=fields or list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)
    temporary.replace(path)


def record_rows(records, data_dir, split="train"):
    return [{"split": split, "relative_path": r["path"].relative_to(data_dir).as_posix(),
             "source_id": r["source_id"], "label": r["label"], "fold": r["fold"]} for r in records]


def source_counts(records):
    return {label: len({r["source_id"] for r in records if r["label"] == label})
            for label in sorted({r["label"] for r in records})}


def nested_subsets(records, seed):
    """Shuffle sources within each binary class, then take nested prefixes.

    Include EVERY window belonging to a chosen source. Ceiling per class keeps
    both classes present; the exact source count is recorded, not assumed.
    """
    if not records or len({r["path"] for r in records}) != len(records):
        raise ValueError("Empty training pool or duplicate audio paths.")
    source_labels = {}
    for record in records:
        previous = source_labels.setdefault(record["source_id"], record["label"])
        if previous != record["label"]:
            raise ValueError("One source_id has multiple labels.")
    if set(source_labels.values()) != {"other", "siren"}:
        raise ValueError("Expected both other and siren in training pool.")
    rng = np.random.default_rng(seed)
    order = {label: rng.permutation(sorted(s for s, value in source_labels.items() if value == label)).tolist()
             for label in ("other", "siren")}
    subsets = {}
    previous = set()
    for fraction in FRACTIONS:
        selected = {s for ids in order.values() for s in ids[:max(1, math.ceil(len(ids) * fraction))]}
        assert previous <= selected
        subsets[int(fraction * 100)] = [r for r in records if r["source_id"] in selected]
        previous = selected
    return subsets


def make_plan(train_records, repeats, seed):
    if repeats < 1 or seed < 0 or seed + repeats + 10000 >= 2**32:
        raise ValueError("Invalid repeat count or seed range.")
    return [{"repeat": i + 1, "subset_seed": seed + i, "training_seed": seed + 10000 + i,
             "subsets": nested_subsets(train_records, seed + i)} for i in range(repeats)]


def serializable_plan(plan):
    return [{"repeat": p["repeat"], "subset_seed": p["subset_seed"], "training_seed": p["training_seed"],
             "subsets": {str(percent): {"source_ids": sorted({r["source_id"] for r in selected}),
                                       "n_sources": len({r["source_id"] for r in selected}),
                                       "n_windows": len(selected), "sources_per_class": source_counts(selected)}
                         for percent, selected in p["subsets"].items()}} for p in plan]


def binary_metrics(y_true, probabilities):
    y_true, probabilities = np.asarray(y_true), np.asarray(probabilities)
    if (y_true.ndim != 1 or set(y_true.tolist()) != {0, 1}
            or probabilities.shape != (len(y_true), 2) or not np.isfinite(probabilities).all()
            or np.any(probabilities < 0) or np.any(probabilities > 1)
            or not np.allclose(probabilities.sum(axis=1), 1, atol=1e-4)):
        raise ValueError("Expected both classes and finite two-class probabilities.")
    predicted = probabilities.argmax(axis=1)
    tn = int(np.sum((y_true == 0) & (predicted == 0)))
    fp = int(np.sum((y_true == 0) & (predicted == 1)))
    fn = int(np.sum((y_true == 1) & (predicted == 0)))
    tp = int(np.sum((y_true == 1) & (predicted == 1)))
    f1_other = 2 * tn / (2 * tn + fp + fn)
    f1_siren = 2 * tp / (2 * tp + fp + fn)
    return {"accuracy": (tn + tp) / len(y_true), "macro_f1": (f1_other + f1_siren) / 2,
            "siren_recall": tp / (tp + fn), "siren_precision": tp / (tp + fp) if tp + fp else 0.0,
            "false_alarm_rate": fp / (tn + fp), "tn": tn, "fp": fp, "fn": fn, "tp": tp}


def aggregate_results(results):
    summary = []
    for model in MODELS:
        for percent in (25, 50, 75, 100):
            rows = [r for r in results if r["model"] == model and r["train_percent"] == percent]
            if not rows:
                continue
            if len({r["repeat"] for r in rows}) != len(rows):
                raise ValueError("Duplicate completed trial.")
            if len({r["train_sources"] for r in rows}) != 1:
                raise ValueError("Training source counts differ across repetitions at one fraction.")
            item = {"model": model, "train_percent": percent, "train_sources": rows[0]["train_sources"],
                    "n_repeats": len(rows), "train_windows_mean": float(np.mean([r["train_windows"] for r in rows]))}
            for metric in METRICS:
                values = np.asarray([r[metric] for r in rows], dtype=float)
                item.update({f"{metric}_mean": float(values.mean()), f"{metric}_std": float(values.std(ddof=0))})
            summary.append(item)
    indexed = {(r["repeat"], r["model"], r["train_percent"]): r for r in results}
    deltas, paired = [], []
    for repeat in sorted({r["repeat"] for r in results}):
        changes = {}
        for model in MODELS:
            low, high = indexed.get((repeat, model, 25)), indexed.get((repeat, model, 100))
            if low is None or high is None:
                continue
            delta = {"repeat": repeat, "model": model,
                     **{f"delta_{metric}": high[metric] - low[metric] for metric in METRICS}}
            deltas.append(delta)
            changes[model] = delta
        if set(changes) == set(MODELS):
            paired.append({"repeat": repeat,
                           "delta_accuracy_crnn": changes["crnn"]["delta_accuracy"],
                           "delta_accuracy_yamnet": changes["yamnet"]["delta_accuracy"],
                           "difference_in_accuracy_gains": changes["crnn"]["delta_accuracy"] - changes["yamnet"]["delta_accuracy"]})
    gain_summary = {"std_ddof": 0, "paired_repeats": len(paired), "models": {}}
    for model in MODELS:
        rows = [r for r in deltas if r["model"] == model]
        if rows:
            gain_summary["models"][model] = {"n_repeats": len(rows), **{
                metric: {"mean": float(np.mean([r[f"delta_{metric}"] for r in rows])),
                         "std": float(np.std([r[f"delta_{metric}"] for r in rows], ddof=0))} for metric in METRICS}}
    if paired:
        values = np.asarray([r["difference_in_accuracy_gains"] for r in paired])
        gain_summary["difference_in_accuracy_gains"] = {
            "mean": float(values.mean()), "std": float(values.std(ddof=0)),
            "crnn_larger_count": int(np.sum(values > 1e-12)),
            "yamnet_larger_count": int(np.sum(values < -1e-12)),
            "tie_count": int(np.sum(np.abs(values) <= 1e-12)),
        }
    return summary, deltas, paired, gain_summary


def plot_summaries(summary, out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    for metric, label in (("accuracy", "Accuracy"), ("siren_recall", "Siren Recall"),
                          ("false_alarm_rate", "False alarm rate")):
        fig, ax = plt.subplots(figsize=(8, 5))
        for model, display in (("crnn", "CRNN"), ("yamnet", "Frozen YAMNet + LSTM")):
            rows = sorted((r for r in summary if r["model"] == model), key=lambda r: r["train_sources"])
            if not rows:
                continue
            x = np.asarray([r["train_sources"] for r in rows])
            mean = np.asarray([r[f"{metric}_mean"] for r in rows]) * 100
            std = np.asarray([r[f"{metric}_std"] for r in rows]) * 100
            line, = ax.plot(x, mean, "o-", label=display)
            ax.fill_between(x, np.clip(mean - std, 0, 100), np.clip(mean + std, 0, 100),
                            color=line.get_color(), alpha=0.15)
        ax.set(xlabel="Number of training source IDs", ylabel=f"{label} [%]",
               title="Fixed evaluation set; mean +/- SD across completed repetitions")
        ax.grid(True, alpha=0.3)
        ax.legend()
        fig.tight_layout()
        fig.savefig(Path(out_dir) / f"learning_curve_{metric}.png", dpi=160)
        plt.close(fig)
