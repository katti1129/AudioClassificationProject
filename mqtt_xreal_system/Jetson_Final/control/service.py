"""MQTT supervisor: python -m mqtt_xreal_system.Jetson_Final.control.service --model model/best.keras"""
import argparse
import json
import os
from pathlib import Path
from queue import Queue, Empty, Full
import signal
import sys
import tempfile
import threading

import paho.mqtt.client as mqtt
from .process_controller import ProcessController


def run(controller, broker, port, topic, stop_event=None):
    stop_event = stop_event or threading.Event()
    commands = Queue(maxsize=32)
    reconnect = threading.Event()
    client = mqtt.Client(mqtt.CallbackAPIVersion.VERSION2, client_id="jetson-detector-control", clean_session=True)
    status_topic, command_topic = topic + "/control/status", topic + "/control/command"
    offline = controller.status() | dict(state="offline", detail="Controller disconnected")
    client.will_set(status_topic, json.dumps(offline), qos=0, retain=False)
    client.reconnect_delay_set(1, 5)
    client.max_queued_messages_set(1)

    def connected(client, userdata, flags, reason, properties):
        if not reason.is_failure:
            # Serialize session reset with commands on the supervisor thread.
            reconnect.set()
            client.subscribe(command_topic, qos=0)
            print(f"[Control] Connected to {broker}:{port}", flush=True)
        else:
            print(f"[Control] Connection rejected: {reason}", flush=True)

    def message(client, userdata, packet):
        if packet.topic == command_topic and len(packet.payload) <= 1024 and not packet.retain:
            try:
                commands.put_nowait(packet.payload)
            except Full:
                pass

    client.on_connect, client.on_message = connected, message
    client.on_disconnect = lambda _c, _u, _f, reason, _p: print(f"[Control] Disconnected: {reason}; reconnecting", flush=True)
    client.connect_async(broker, port, keepalive=5)
    client.loop_start()
    try:
        while not stop_event.is_set():
            if reconnect.is_set():
                reconnect.clear()
                controller.new_session()
                print("[Control] New command session", flush=True)
            for _ in range(32):
                try:
                    controller.handle(commands.get_nowait())
                except Empty:
                    break
            controller.tick()
            if client.is_connected():
                client.publish(status_topic, json.dumps(controller.status()), qos=0, retain=False)
            stop_event.wait(.5)
    finally:
        controller.close()
        if client.is_connected():
            offline = controller.status() | dict(state="offline", detail="Controller stopped")
            client.publish(status_topic, json.dumps(offline), qos=0, retain=False).wait_for_publish(timeout=1)
        client.disconnect()
        client.loop_stop()


def main():
    parser = argparse.ArgumentParser(description="Wait for Beam Pro START/STOP; does not run inference until START")
    parser.add_argument("--model", required=True, type=Path)
    parser.add_argument("--broker", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=1883)
    parser.add_argument("--topic", default="research/ambulance/v1/state")
    parser.add_argument("--log-dir", type=Path, default=Path("experiment_logs"))
    parser.add_argument("--use-gpu", action="store_true", help="Default is the existing CPU configuration")
    parser.add_argument("--measure-latency", action="store_true")
    args = parser.parse_args()
    if not args.model.is_file() or not 1 <= args.port <= 65535 or not args.topic or any(c in args.topic for c in "+#\0"):
        parser.error("Existing model, valid port and non-wildcard topic required")
    repo = Path(__file__).resolve().parents[3]
    logs = args.log_dir.resolve()
    logs.mkdir(parents=True, exist_ok=True)
    # Only one supervisor per user; never let two identical MQTT clients fight/restart children.
    import fcntl  # Production service is Linux/Jetson only; core tests also run on Windows.
    lock = open(Path(tempfile.gettempdir()) / f"ambulance-control-{os.getuid()}.lock", "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        parser.exit(1, "Another detector controller is already running.\n")
    event = threading.Event()
    for sig in (signal.SIGTERM, signal.SIGINT):
        signal.signal(sig, lambda *_: event.set())
    with tempfile.TemporaryDirectory(prefix="ambulance-control-") as directory:
        health = Path(directory) / "health.json"
        command = [sys.executable, "-u", "-m", "mqtt_xreal_system.Jetson_Final.app.realtime_xreal_system",
                   "--headless", "--model", str(args.model.resolve()), "--broker", args.broker,
                   "--port", str(args.port), "--topic", args.topic, "--log-dir", str(logs),
                   "--control-health-file", str(health)]
        if args.measure_latency:
            command.append("--measure-latency")
        env = dict(os.environ)
        if not args.use_gpu:
            env["CUDA_VISIBLE_DEVICES"] = "-1"
        controller = ProcessController(command, repo, health, logs / "detector.log", env=env)
        run(controller, args.broker, args.port, args.topic, event)


if __name__ == "__main__":
    main()
