"""Launch the real supervisor with a synthetic child for Unity's localhost test."""
import os
from pathlib import Path
import sys
import threading
import time
from ..control.process_controller import ProcessController
from ..control.service import run

if __name__ == "__main__":
    port, directory = int(sys.argv[1]), Path(sys.argv[2])
    sys.stdout = open(directory / "service.log", "w", encoding="utf-8", buffering=1)
    sys.stderr = sys.stdout
    health = directory / "health.json"
    controller = ProcessController([sys.executable, "-u", "-m",
        "mqtt_xreal_system.Jetson_Final.tests.control_test_child", str(health)],
        Path.cwd(), health, directory / "child.log", env=dict(os.environ))
    event = threading.Event()
    def watchdog():
        deadline = time.monotonic() + 45
        while not (directory / "shutdown").exists() and time.monotonic() < deadline:
            time.sleep(.1)
        event.set()
    threading.Thread(target=watchdog, daemon=True).start()
    run(controller, "127.0.0.1", port, "test/control/state", event)
