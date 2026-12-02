"""Local, atomic health handoff from the detector to its supervising process."""
import json
import os
import time
from pathlib import Path


def write_health(path, ready):
    path = Path(path)
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps({"ready": bool(ready), "monotonic": time.monotonic()}), encoding="utf-8")
    os.replace(temporary, path)
