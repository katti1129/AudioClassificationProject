import ast
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch

from mqtt_xreal_system.Jetson_Final.control.health import write_health
from mqtt_xreal_system.Jetson_Final.control.install_service import render
from mqtt_xreal_system.Jetson_Final.control.process_controller import ProcessController


class ControlTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name)
        self.now = 10
        self.child = Mock()
        self.child.poll.return_value = None
        self.factory = Mock(return_value=self.child)
        self.controller = ProcessController(["python", "fixed-detector"], self.path,
            self.path / "health.json", self.path / "detector.log", factory=self.factory, clock=lambda: self.now)
        def clean():
            self.child.poll.return_value = 0
            self.controller.close()
        self.addCleanup(clean)

    def command(self, action, request="req", **overrides):
        return json.dumps(dict(version=1, command=action, request_id=request,
                              session_id=self.controller.session_id) | overrides).encode()

    def ready(self):
        with patch("time.monotonic", return_value=self.now):
            write_health(self.controller.health_file, True)
        self.controller.tick()

    def test_start_waits_for_real_health_and_is_idempotent(self):
        self.assertTrue(self.controller.handle(self.command("start")))
        self.assertEqual(self.controller.state, "starting")
        self.assertFalse(self.controller.handle(self.command("start")))
        self.controller.handle(self.command("start", "second"))
        self.assertEqual(self.factory.call_count, 1)
        self.assertFalse(self.factory.call_args.kwargs["shell"])
        self.ready()
        self.assertEqual(self.controller.state, "running")
        self.now += 4
        self.controller.tick()
        self.assertEqual(self.controller.state, "error")
        self.ready()
        self.assertEqual(self.controller.state, "running")

    def test_stop_waits_for_exit_before_idle(self):
        self.controller.handle(self.command("start"))
        self.controller.handle(self.command("stop", "stop"))
        self.assertEqual(self.controller.state, "stopping")
        self.child.terminate.assert_called_once()
        self.controller.handle(self.command("start", "again"))
        self.assertEqual(self.factory.call_count, 1)
        self.child.poll.return_value = 0
        self.controller.tick()
        self.assertEqual(self.controller.state, "idle")
        self.assertFalse(self.controller.status()["process_running"])

    def test_stop_timeout_kills_only_owned_child(self):
        self.controller.start()
        self.controller.stop()
        self.now += 11
        self.controller.tick()
        self.child.kill.assert_called_once()

    def test_crash_and_startup_timeout_are_reported(self):
        self.controller.start()
        self.now += 121
        self.controller.tick()
        self.assertEqual(self.controller.state, "error")
        self.child.poll.return_value = 1
        self.controller.tick()
        self.assertIn("exited (1)", self.controller.detail)
        self.assertIsNone(self.controller.process)

    def test_rejects_retained_old_session_and_arbitrary_commands(self):
        command = self.command("start")
        self.assertFalse(self.controller.handle(command, retained=True))
        self.controller.new_session()
        self.assertFalse(self.controller.handle(command))
        for payload in (b"{bad", b"[]", b"null", b"x" * 1025, self.command("rm -rf /"),
                        self.command("start", version=True), self.command("start", request_id="")):
            self.assertFalse(self.controller.handle(payload), payload)
        self.factory.assert_not_called()

    def test_start_failure_does_not_claim_running(self):
        self.factory.side_effect = OSError("failed")
        self.controller.start()
        self.assertEqual(self.controller.state, "error")
        self.assertIsNone(self.controller.process)

    def test_unit_keeps_exact_interpreter_and_paths(self):
        unit = render("/home/cps/env/bin/python", "/home/cps/My Project", "/home/cps/best.keras", "/tmp/logs", "cps")
        self.assertIn('ExecStart="/home/cps/env/bin/python"', unit)
        self.assertIn('WorkingDirectory=/home/cps/My Project\n', unit)
        self.assertIn("KillMode=control-group", unit)
        self.assertIn("control.service", unit)

    def test_headless_main_uses_core_event_loop_and_handles_sigterm(self):
        # Execute the actual main() with fake hardware/Qt; ML imports are deliberately not required.
        source = Path(__file__).parents[1] / "app/legacy_gui.py"
        function = next(n for n in ast.parse(source.read_text(encoding="utf-8")).body
                        if isinstance(n, ast.FunctionDef) and n.name == "main")
        app = Mock(); app.exec.return_value = 0
        stream = Mock(); stream.__enter__ = Mock(return_value=stream); stream.__exit__ = Mock(return_value=False)
        namespace = dict(QCoreApplication=Mock(return_value=app), QApplication=Mock(),
            sys=Mock(argv=[]), signal=Mock(SIGINT=2, SIGTERM=15), shutdown=Mock(),
            load_model=Mock(), MODEL_PATH="model", ReduceSumLayer=object,
            initialize_respeaker=Mock(return_value=None), find_respeaker_audio_device=Mock(return_value=1),
            sd=Mock(InputStream=Mock(return_value=stream)), CHANNELS=1, RATE=16000, CHUNK=2048,
            audio_callback=Mock(), threading=Mock(), buffer_update_thread=Mock(), doa_update_thread=Mock(),
            inference_thread=Mock(), NotificationWindow=Mock(), QTimer=Mock(), time=Mock(), print=Mock())
        exec(compile(ast.Module(body=[function], type_ignores=[]), str(source), "exec"), namespace)
        namespace["main"](headless=True)
        namespace["QCoreApplication"].assert_called_once()
        namespace["QApplication"].assert_not_called()
        namespace["NotificationWindow"].assert_not_called()
        handler = next(c.args[1] for c in namespace["signal"].signal.call_args_list if c.args[0] == 15)
        handler(15, None)
        namespace["shutdown"].assert_called_with(app)
        self.assertFalse(namespace["is_running"])


if __name__ == "__main__":
    unittest.main()
