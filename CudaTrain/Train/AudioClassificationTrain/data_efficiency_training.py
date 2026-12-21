"""TensorFlow backend. Imported only when training, never by --plan-only."""

import gc
import time

import numpy as np
import tensorflow as tf
from sklearn.metrics import classification_report
from sklearn.utils.class_weight import compute_class_weight

from Without9Fold import TrainCRNN_Mix as crnn
import TrainTransferLearning_4Fold as transfer
from data_efficiency_utils import binary_metrics, write_csv, write_json


def augment_logmel(logmel, rng):
    """Same mask ranges/probability as CRNN; no mutation of cached features."""
    x = logmel.copy()
    if rng.random() > 0.5:
        return x
    frequency = int(rng.integers(0, 13))
    start = int(rng.integers(0, max(1, x.shape[0] - frequency)))
    x[start:start + frequency, :] = 0
    duration = int(rng.integers(0, 9))
    start = int(rng.integers(0, max(1, x.shape[1] - duration)))
    x[:, start:start + duration] = 0
    return x


class FeatureSequence(tf.keras.utils.Sequence):
    def __init__(self, x, y, indexes, batch_size, model_name, training, seed):
        super().__init__(workers=1, use_multiprocessing=False, max_queue_size=2)
        self.x, self.y = x, y
        self.indexes = np.asarray(indexes, dtype=np.int64)
        self.batch_size, self.model_name = batch_size, model_name
        self.training, self.seed, self.epoch = training, seed, -1
        self.on_epoch_end()

    def __len__(self):
        return (len(self.indexes) + self.batch_size - 1) // self.batch_size

    def on_epoch_end(self):
        self.epoch += 1
        self.order = np.arange(len(self.indexes))
        if self.training:
            np.random.default_rng(np.random.SeedSequence([self.seed, self.epoch, 0])).shuffle(self.order)

    def __getitem__(self, index):
        selected = self.indexes[self.order[index * self.batch_size:(index + 1) * self.batch_size]]
        x = self.x[selected].copy()
        if self.training and self.model_name == "crnn":
            for position, global_index in enumerate(selected):
                rng = np.random.default_rng(np.random.SeedSequence([self.seed, self.epoch, int(global_index), 1]))
                x[position, :, :, 0] = augment_logmel(x[position, :, :, 0], rng)
        y = self.y[selected]
        if self.model_name == "crnn":
            y = tf.keras.utils.to_categorical(y, num_classes=2)
        return x, y


def load_features(records, label_map, model_names):
    """Compute CRNN frontend ONCE per invocation; validate existing YAMNet NPZs."""
    result = {}
    if "yamnet" in model_names:
        x, y, lookup = transfer.load_features(records, label_map)
        indexes = np.asarray([lookup[r["path"]] for r in records])
        expected = np.asarray([label_map[r["label"]] for r in records])
        if not np.array_equal(y[indexes], expected):
            raise RuntimeError("YAMNet features are not aligned with record labels.")
        result["yamnet"] = x[indexes]
    if "crnn" in model_names:
        x = np.empty((len(records), 128, 32, 1), dtype=np.float32)
        for index, record in enumerate(records):
            mel = crnn.wav_to_logmelspec(record["path"])
            if mel.shape != (128, 32) or not np.isfinite(mel).all():
                raise ValueError(f"Invalid CRNN features: {record['path']}")
            x[index, :, :, 0] = mel
            if (index + 1) % 1000 == 0 or index + 1 == len(records):
                print(f"[CRNN frontend] {index + 1}/{len(records)}", flush=True)
        result["crnn"] = x
    for array in result.values():
        array.setflags(write=False)
    return result


def fit_trial(model_name, x, y, indexes, records, data_dir, out_dir, job, settings):
    tf.keras.backend.clear_session()
    tf.keras.utils.set_random_seed(job["training_seed"])
    model = crnn.build_crnn(2, x.shape[2]) if model_name == "crnn" else transfer.build_rnn_model(x.shape[1:], 2)
    if model_name == "crnn":
        weights = compute_class_weight(class_weight="balanced", classes=np.array([0, 1]), y=y[indexes["train"]])
        weights[1] *= 0.3
        class_weight = {i: float(weight) for i, weight in enumerate(weights)}
    else:
        class_weight = None
    sequences = {name: FeatureSequence(x, y, selected, settings["batch_size"], model_name,
                                       name == "train", job["training_seed"])
                 for name, selected in indexes.items()}
    print(f"[Fit] {model_name} repeat={job['repeat']} data={job['train_percent']}% "
          f"sources={job['train_sources']} windows={job['train_windows']}", flush=True)
    # ModelCheckpoint formats braces even without epoch placeholders. Escape
    # literal braces so Windows temporary directories and user paths also work.
    checkpoint_path = str(out_dir / "best.keras").replace("{", "{{").replace("}", "}}")
    started = time.perf_counter()
    history = model.fit(
        sequences["train"], validation_data=sequences["validation"], shuffle=False,
        epochs=settings["epochs"][model_name], class_weight=class_weight,
        callbacks=[
            tf.keras.callbacks.EarlyStopping(monitor="val_loss", mode="min", patience=settings["patience"],
                                             restore_best_weights=True, verbose=1),
            tf.keras.callbacks.ModelCheckpoint(checkpoint_path, monitor="val_loss", mode="min", save_best_only=True),
            tf.keras.callbacks.CSVLogger(out_dir / "history.csv"), tf.keras.callbacks.TerminateOnNaN(),
        ], verbose=2,
    )
    fit_seconds = time.perf_counter() - started
    losses = np.asarray(history.history["val_loss"])
    if not np.isfinite(losses).all() or not (out_dir / "best.keras").is_file():
        raise RuntimeError("No finite best checkpoint. Test was not evaluated.")
    model.load_weights(out_dir / "best.keras")
    best = int(losses.argmin())
    selection = {"best_epoch": best + 1, "stopped_epoch": len(losses), "best_val_loss": float(losses[best]),
                 "best_val_accuracy": float(history.history["val_accuracy"][best])}
    write_json(out_dir / "model_selection.json", selection)
    transfer.save_curves(history, out_dir)
    # No threshold tuning or checkpoint selection using Test.
    probabilities = model.predict(sequences["test"], verbose=1)
    test_y = y[indexes["test"]]
    metrics = {**job, **binary_metrics(test_y, probabilities), **selection,
               "fit_seconds": fit_seconds, "steps_per_epoch": len(sequences["train"]),
               "total_params": model.count_params(),
               "trainable_params": int(sum(np.prod(w.shape) for w in model.trainable_weights))}
    report = classification_report(test_y, probabilities.argmax(axis=1), labels=[0, 1],
                                   target_names=["other", "siren"], output_dict=True, zero_division=0)
    write_json(out_dir / "test_metrics.json", {"metrics": metrics, "classification_report": report,
                                               "class_weight": class_weight})
    cm = np.array([[metrics["tn"], metrics["fp"]], [metrics["fn"], metrics["tp"]]])
    np.save(out_dir / "cm.npy", cm)
    transfer.save_confusion_matrix(cm, ["other", "siren"], out_dir / "confusion_matrix.png")
    rows = [{"relative_path": records[int(i)]["path"].relative_to(data_dir).as_posix(),
             "source_id": records[int(i)]["source_id"], "true_label": records[int(i)]["label"],
             "predicted_label": ["other", "siren"][int(p.argmax())], "siren_probability": float(p[1])}
            for i, p in zip(indexes["test"], probabilities)]
    write_csv(out_dir / "test_predictions.csv", rows)
    del model, sequences, history
    tf.keras.backend.clear_session()
    gc.collect()
    return metrics
