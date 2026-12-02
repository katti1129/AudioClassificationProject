"""Generate (do not install) a systemd unit using this interpreter and checkout."""
import argparse
import getpass
from pathlib import Path
import shlex
import sys
import tempfile


def quote(value, executable=False):
    value = str(value)
    if "\n" in value or "\r" in value or "\0" in value:
        raise ValueError("Paths must not contain control characters")
    value = value.replace("%", "%%").replace("\\", "\\\\").replace('"', '\\"')
    if executable:
        value = value.replace("$", "$$")
    return '"' + value + '"'


def scalar(value):
    # User= and WorkingDirectory= do not use ExecStart's shell-style unquoting.
    value = str(value)
    if any(c in value for c in "\n\r\0") or value != value.strip() or value.endswith("\\"):
        raise ValueError("Invalid scalar unit setting")
    return value.replace("%", "%%")


def render(python, repo, model, logs, user, broker="127.0.0.1", port=1883):
    command = [python, "-u", "-m", "mqtt_xreal_system.Jetson_Final.control.service",
               "--model", model, "--log-dir", logs, "--broker", broker, "--port", str(port)]
    return "\n".join([
        "[Unit]", "Description=Beam Pro detector start/stop controller",
        "Wants=network-online.target mosquitto.service", "After=network-online.target mosquitto.service", "",
        "[Service]", "Type=simple", "User=" + scalar(user), "WorkingDirectory=" + scalar(repo),
        "ExecStart=" + " ".join(quote(a, executable=True) for a in command),
        "Environment=PYTHONUNBUFFERED=1", "Restart=on-failure", "RestartSec=3",
        "KillMode=control-group", "TimeoutStopSec=20", "", "[Install]", "WantedBy=multi-user.target", ""])


def main():
    parser = argparse.ArgumentParser(description="Run WITHOUT sudo inside the working inference environment")
    parser.add_argument("--model", required=True, type=Path)
    parser.add_argument("--log-dir", type=Path, default=Path("experiment_logs"))
    parser.add_argument("--broker", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=1883)
    parser.add_argument("--output", type=Path, default=Path(tempfile.gettempdir()) / "ambulance-control.service")
    args = parser.parse_args()
    if not args.model.is_file():
        parser.error("Model not found")
    if getpass.getuser() == "root":
        parser.error("Run as your normal Jetson user, without sudo")
    repo = Path(__file__).resolve().parents[3]
    args.output.write_text(render(sys.executable, repo, args.model.resolve(), args.log_dir.resolve(),
                                  getpass.getuser(), args.broker, args.port), encoding="utf-8")
    print(f"Generated {args.output}; Python={sys.executable}")
    print(f"sudo install -m 644 {shlex.quote(str(args.output))} /etc/systemd/system/ambulance-control.service")
    print("sudo systemctl daemon-reload")
    print("sudo systemctl enable --now mosquitto.service ambulance-control.service")


if __name__ == "__main__":
    main()
