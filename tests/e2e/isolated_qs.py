import json
import os
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def run_qml(test, qml, screens=()):
    with tempfile.TemporaryDirectory(prefix="nonchalant-qs-") as directory:
        fixture = Path(directory)
        for name in ("modules", "config", "assets", "scripts", "version"):
            (fixture / name).symlink_to(ROOT / name, target_is_directory=(ROOT / name).is_dir())
        (fixture / "shell.qml").write_text(qml)
        home = fixture / "home"
        (home / ".config/nonchalant/config").mkdir(parents=True)
        runtime = fixture / "runtime"
        runtime.mkdir(mode=0o700)
        bus_config = fixture / "dbus.conf"
        bus_config.write_text('<busconfig><type>session</type><auth>EXTERNAL</auth>'
            f'<listen>unix:path={runtime / "bus"}</listen>'
            '<policy context="default"><allow send_destination="*"/>'
            '<allow receive_sender="*"/><allow own="*"/></policy></busconfig>')
        env = {**os.environ, "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"),
               "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
               "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(runtime),
               "QT_QPA_PLATFORM": "offscreen", "QT_QUICK_BACKEND": "software",
               "NONCHALANT_COMPOSITOR": "niri", "NIRI_SOCKET": str(fixture / "no-compositor.sock")}
        if screens:
            config = fixture / "screens.json"
            config.write_text(json.dumps({"screens": [
                {"name": name, "x": index * 1024, "width": 1024, "height": 768}
                for index, name in enumerate(screens)
            ]}))
            env["QT_QPA_PLATFORM"] = f"offscreen:configfile={config}"
        for key in ("WAYLAND_DISPLAY", "WAYLAND_SOCKET", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE",
                    "DBUS_SESSION_BUS_ADDRESS", "DBUS_STARTER_ADDRESS", "DBUS_STARTER_BUS_TYPE"):
            env.pop(key, None)
        result = subprocess.run(["dbus-run-session", f"--config-file={bus_config}", "--", "qs", "-p", str(fixture),
                                 "--no-duplicate", "--no-color"],
                                env=env, capture_output=True, text=True, timeout=25)
        output = result.stdout + result.stderr
        test.assertEqual(result.returncode, 0, output)
        test.assertNotIn("FAIL!", output, output)
        test.assertNotIn("Binding loop", output, output)
        return output
