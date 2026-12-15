"""Synthetic detector for process/MQTT integration tests only. No hardware imports."""
from pathlib import Path
import sys
import time
from ..control.health import write_health

if __name__ == "__main__":
    deadline = time.monotonic() + 40
    while time.monotonic() < deadline:
        write_health(Path(sys.argv[1]), True)
        time.sleep(.2)
