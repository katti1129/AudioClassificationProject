"""Run from repository root: python -m mqtt_xreal_system.Jetson_Final.app.realtime_xreal_system --model /path/best.keras"""
import sys
import threading
import time
from datetime import datetime, timezone

from ..config.config import parse_args
from ..mqtt.mqtt_bridge import SirenMqttPublisher
from ..telemetry.experiment_logger import ExperimentLogger
from .state_relay import StateRelay
from ..control.health import write_health
from ..control.detector_lock import detector_lock


def main(argv=None):
    config = parse_args(argv)
    with detector_lock():
        _run(config)


def _run(config):
    # Heavy hardware/ML imports are delayed so --help works on a development PC.
    from . import legacy_gui as gui
    from PySide6.QtWidgets import QLabel
    relay = StateRelay()
    gui.MODEL_PATH = str(config.model.resolve())
    publisher = SirenMqttPublisher(broker_host=config.broker, broker_port=config.port,
                                  topic=config.topic, min_publish_interval=config.interval)
    logger = ExperimentLogger(config.log_dir)
    probe = None
    if config.measure_latency:
        from ..telemetry.latency_probe import LatencyProbe
        probe = LatencyProbe(config.broker, config.port, config.topic,
                             config.latency_onset_threshold, config.latency_quiet_seconds)
        gui.latency_probe = probe
        print("[Latency] ON: isolated sound onset; rearm after quiet. Unity measurement must also be ON.")
    stop = threading.Event()
    original_update, original_audio = gui.update_gui_state, gui.audio_callback

    def update(final_class, confidence, rms, latency):
        original_update(final_class, confidence, rms, latency)
        relay.update(final_class, confidence, rms, latency, gui.last_result_timing if probe else None)

    def audio(indata, frames, time_info, status):
        original_audio(indata, frames, time_info, status)
        relay.audio_received()

    gui.update_gui_state, gui.audio_callback = update, audio
    original_window = gui.NotificationWindow

    class ConnectedWindow(original_window):
        def __init__(self):
            super().__init__()
            self.setFixedSize(460, 300)
            self.mqtt_label = QLabel("MQTT: connecting")
            self.container.layout().addWidget(self.mqtt_label)

        def refresh_display(self):
            super().refresh_display()
            fresh = relay.snapshot(config.result_ttl) is not None
            self.mqtt_label.setText(
                f"MQTT: {'connected' if publisher.connected else 'disconnected / retrying'}"
                f" | AI: {'fresh' if fresh else 'waiting / stale'}"
                f"\nCSV: {logger.error or ('ON' if logger.path else 'OFF')} | dropped: {logger.dropped}")

    gui.NotificationWindow = ConnectedWindow

    def publish_loop():
        next_health = 0
        last_sent = float("-inf")
        while not stop.is_set():
            sample = relay.snapshot(config.result_ttl, with_measurement=probe is not None)
            sent = False
            if sample is not None:
                # Read DOA at publish time, not at start of the 1 s audio window.
                sample["doa_deg"] = gui.get_current_direction_value()
                measurement = sample.pop("measurement", None)
                observer = (lambda stamp, sent, m=measurement: probe.published(m, stamp, sent)) if probe else None
                sent = publisher.publish_state(**sample, on_published=observer)
                if sent:
                    last_sent = time.monotonic()
                logger.submit(dict(sample, timestamp=datetime.now(timezone.utc).isoformat(), mqtt_connected=publisher.connected))
            if config.control_health_file and time.monotonic() >= next_health:
                write_health(config.control_health_file, sample is not None and publisher.connected and time.monotonic() - last_sent < 1)
                next_health = time.monotonic() + .5
            # Expired AI/audio state is never re-stamped and replayed as fresh.
            stop.wait(config.interval)

    worker = threading.Thread(target=publish_loop, daemon=True, name="mqtt-state-relay")
    worker.start()
    try:
        gui.main(headless=config.headless)
    finally:
        stop.set()
        worker.join(timeout=2)
        publisher.close()
        logger.close()
        if probe:
            probe.close()
            gui.latency_probe = None


if __name__ == "__main__":
    main()
