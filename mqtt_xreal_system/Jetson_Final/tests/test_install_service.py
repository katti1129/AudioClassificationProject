"""Check unit syntax with systemd itself when running on Linux."""
import getpass
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from mqtt_xreal_system.Jetson_Final.control.install_service import render


class InstallServiceTests(unittest.TestCase):
    def test_scalar_settings_are_not_shell_quoted(self):
        unit = render("/opt/my env/bin/python", "/opt/my project", "/opt/best.keras", "/tmp/logs", "cps")
        self.assertIn("\nUser=cps\n", unit)
        self.assertIn("\nWorkingDirectory=/opt/my project\n", unit)
        self.assertIn('ExecStart="/opt/my env/bin/python"', unit)

    @unittest.skipUnless(sys.platform == "linux" and shutil.which("systemd-analyze"), "Requires Linux systemd-analyze")
    def test_generated_unit_passes_systemd_verify(self):
        # Verifies the real generated file; never installs or starts a service.
        with tempfile.TemporaryDirectory(prefix="ambulance unit ") as folder:
            unit = Path(folder) / "ambulance-control.service"
            unit.write_text(render(sys.executable, folder, Path(folder) / "best.keras",
                                   Path(folder) / "logs", getpass.getuser()), encoding="utf-8")
            result = subprocess.run(["systemd-analyze", "verify", str(unit)], capture_output=True, text=True)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
