import importlib.machinery
import importlib.util
from pathlib import Path
import platform
import subprocess
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
loader = importlib.machinery.SourceFileLoader("keys", str(ROOT / "function-keys/a1016-keys"))
spec = importlib.util.spec_from_loader(loader.name, loader)
keys = importlib.util.module_from_spec(spec)
loader.exec_module(keys)


class DeviceSelection(unittest.TestCase):
    def test_ambiguous_and_missing_device(self):
        for found, selection in [({}, None), ({1: "A", 2: "B"}, None), ({1: "A"}, 2)]:
            with self.assertRaises(ValueError):
                keys.select(found, selection)
        self.assertEqual(keys.select({1: "A", 2: "B"}, 2), 2)
        self.assertEqual(keys.select({7: "A"}, None), 7)


@unittest.skipUnless(platform.system() == "Darwin", "builds a macOS helper")
class Lifecycle(unittest.TestCase):
    def test_hid_restore_and_edit_chords(self):
        with tempfile.TemporaryDirectory() as temp:
            tool = Path(temp) / "verify"
            subprocess.run(["/usr/bin/xcrun", "clang", "-fobjc-arc", "-Wall", "-Werror", "-framework", "Cocoa",
                            "-framework", "Carbon", "-framework", "IOKit", "-framework", "ApplicationServices",
                            str(ROOT / "tests/test_key_restore.m"), "-o", str(tool)], check=True)
            subprocess.run([str(tool), str(Path(temp) / "snapshot.plist")], check=True)

    def test_staged_install_repeat_probe_remove(self):
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp) / "support"
            app = base / keys.APP_NAME
            agent = Path(temp) / "agents" / (keys.LABEL + ".plist")
            # The fake location stays offline. Exercise the actual build, signatures, probe
            # and restore entry points without registering hotkeys or launching a login item.
            with mock.patch.multiple(keys, BASE=base, APP=app, DEVICE=base/"Device.plist", AGENT=agent), \
                    mock.patch.object(keys, "devices", return_value={0x12340001: "A1016"}), \
                    mock.patch.object(keys, "start") as start, mock.patch.object(keys, "stop"):
                with keys.lock():
                    keys.install(None)
                self.assertEqual(keys.read(agent)["ProgramArguments"], [str(keys.exe(app)), "run"])
                probe = subprocess.check_output([str(keys.exe(app)), "probe"], text=True)
                self.assertIn("Matching keyboard: offline", probe)
                with mock.patch.object(keys, "build", side_effect=AssertionError("unexpected rebuild")):
                    keys.install(None)
                self.assertEqual(start.call_count, 2)
                keys.uninstall()
                self.assertFalse(app.exists())
                self.assertFalse(agent.exists())
                self.assertFalse(keys.DEVICE.exists())

    def test_read_only_probe_with_connected_keyboard(self):
        found = keys.devices()
        if not found:
            self.skipTest("no A1016 connected")
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp)
            app = folder / keys.APP_NAME
            keys.build(app)
            keys.save(folder / "Device.plist", {"LocationID": next(iter(found))})
            output = subprocess.check_output([str(keys.exe(app)), "probe"], text=True)
            self.assertIn("Matching keyboard: connected", output)
            self.assertIn("Matching HID assignments:", output)
