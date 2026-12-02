"""Prevent manual and remotely managed detectors from opening the same microphone."""
from contextlib import contextmanager
import os
from pathlib import Path
import sys
import tempfile


@contextmanager
def detector_lock():
    if sys.platform != "linux":
        yield
        return
    import fcntl
    with open(Path(tempfile.gettempdir()) / f"ambulance-detector-{os.getuid()}.lock", "a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("Another detector is already running; stop it before starting a new one.")
        yield
