"""Only start/stop a locally configured detector. No remotely supplied shell commands."""
import json
import math
import subprocess
import time
import uuid
from collections import deque
from pathlib import Path


class ProcessController:
    def __init__(self, command, cwd, health_file, log_file, env=None, factory=subprocess.Popen,
                 clock=time.monotonic, startup_timeout=120, stop_timeout=10):
        self.command, self.cwd, self.env = list(command), str(cwd), env
        self.health_file, self.log_file = Path(health_file), Path(log_file)
        self.factory, self.clock = factory, clock
        self.startup_timeout, self.stop_timeout = startup_timeout, stop_timeout
        self.process = None
        self.log_stream = None
        self.state, self.detail = "idle", "Ready to start"
        self.session_id = uuid.uuid4().hex
        self.request_id = ""
        self.seen = deque(maxlen=256)
        self.started = self.stopping = 0
        self.was_ready = False

    def new_session(self):
        # A command from before a broker reconnection must not start a detector later.
        self.session_id = uuid.uuid4().hex
        self.seen.clear()
        self.request_id = ""

    def handle(self, payload, retained=False):
        if retained or len(payload) > 1024:
            return False
        try:
            message = json.loads(payload)
        except (ValueError, UnicodeError):
            return False
        if not isinstance(message, dict) or type(message.get("version")) is not int or message["version"] != 1:
            return False
        request = message.get("request_id")
        if message.get("session_id") != self.session_id or not isinstance(request, str) or not 1 <= len(request) <= 64:
            return False
        if message.get("command") not in ("start", "stop"):
            return False
        if request in self.seen:
            return False
        self.seen.append(request)
        self.request_id = request
        if message["command"] == "start":
            self.start()
        else:
            self.stop()
        return True

    def start(self):
        if self.process is not None:
            return  # Includes stopping/error with a still-live child; never duplicate it.
        try:
            self.health_file.unlink(missing_ok=True)
            self.log_file.parent.mkdir(parents=True, exist_ok=True)
            self.log_stream = self.log_file.open("ab", buffering=0)
            self.process = self.factory(self.command, cwd=self.cwd, env=self.env,
                                        stdin=subprocess.DEVNULL, stdout=self.log_stream,
                                        stderr=subprocess.STDOUT, shell=False)
        except OSError as error:
            if self.log_stream:
                self.log_stream.close()
            self.log_stream = None
            self.state, self.detail = "error", f"Start failed: {type(error).__name__}"
            return
        self.started, self.was_ready = self.clock(), False
        self.state, self.detail = "starting", "Loading model and opening microphone"

    def stop(self):
        if self.process is None:
            self.state, self.detail = "idle", "Stopped"
            return
        if self.state == "stopping":
            return
        self.state, self.detail = "stopping", "Closing microphone and saving logs"
        self.stopping = self.clock()
        try:
            self.process.terminate()  # SIGTERM is handled by the detector's Qt event loop.
        except ProcessLookupError:
            pass

    def tick(self):
        if self.process is None:
            return
        code = self.process.poll()
        if code is not None:
            stopped = self.state == "stopping"
            self.process = None
            if self.log_stream:
                self.log_stream.close()
            self.log_stream = None
            self.state = "idle" if stopped else "error"
            self.detail = "Stopped" if stopped else f"Detector exited ({code}); check detector.log"
            return
        now = self.clock()
        if self.state == "stopping":
            if now - self.stopping > self.stop_timeout:
                self.process.kill()
                self.detail = "Stop timeout; terminating detector"
            return
        ready = False
        try:
            health = json.loads(self.health_file.read_text(encoding="utf-8"))
            age = now - float(health["monotonic"])
            ready = health["ready"] is True and math.isfinite(age) and 0 <= age < 3
        except (OSError, ValueError, KeyError, TypeError):
            pass
        if ready:
            self.was_ready = True
            self.state, self.detail = "running", "Audio, inference and MQTT are active"
        elif self.was_ready or now - self.started > self.startup_timeout:
            self.state, self.detail = "error", "No fresh audio/result; stop and check detector.log"

    def status(self):
        return dict(version=1, session_id=self.session_id, request_id=self.request_id,
                    state=self.state, detail=self.detail, process_running=self.process is not None)

    def close(self):
        self.stop()
        if self.process is not None:
            try:
                self.process.wait(timeout=self.stop_timeout)
            except subprocess.TimeoutExpired:
                self.process.kill()
                self.process.wait(timeout=5)
            self.tick()
