import contextlib
import importlib.machinery
import importlib.util
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest
from unittest import mock

cli = Path(__file__).resolve().parents[1] / "skills/pair-a1016-keyboard/scripts/a1016-pair"
loader = importlib.machinery.SourceFileLoader("a1016", str(cli))
spec = importlib.util.spec_from_loader(loader.name, loader)
tool = importlib.util.module_from_spec(spec)
loader.exec_module(tool)
TARGET = "02-00-00-00-00-01"


class PairTests(unittest.TestCase):
    def test_address_formats(self):
        for text in (TARGET, "02:00:00:00:00:01", "020000000001"):
            self.assertEqual(tool.address(text), TARGET)
        for text in ("Apple Wireless Keyboard", "1", "xx-00-00-00-00-00"):
            with self.assertRaises(ValueError):
                tool.address(text)

    def test_working_keyboard_is_left_alone(self):
        working = dict(address=TARGET, paired=True, connected=True)
        with mock.patch.object(tool, "info", return_value=working), mock.patch.object(tool, "classic_window") as window:
            tool.pair(TARGET)
            window.assert_not_called()

    def test_no_pair_command_without_fresh_target(self):
        state = dict(address=TARGET, paired=False, connected=False)
        nearby = [dict(address="02-00-00-00-00-02", name="Apple Wireless Keyboard")]
        with mock.patch.object(tool, "info", return_value=state), mock.patch.object(tool, "inquire", return_value=nearby), \
                mock.patch.object(tool, "classic_window", contextlib.nullcontext), mock.patch.object(subprocess, "run") as run:
            with self.assertRaisesRegex(RuntimeError, "rediscovered"):
                tool.pair(TARGET)
            run.assert_not_called()

    def test_success_requires_verified_state(self):
        start = dict(address=TARGET, paired=False, connected=False)
        end = dict(address=TARGET, paired=True, connected=True)
        for after, works in ((start, False), (end, True)):
            with self.subTest(works=works), mock.patch.object(tool, "info", side_effect=[start, after]), \
                    mock.patch.object(tool, "inquire", return_value=[dict(address=TARGET)]), \
                    mock.patch.object(tool, "classic_window", contextlib.nullcontext), \
                    mock.patch.object(tool, "wait_connected", return_value=end), \
                    mock.patch.object(subprocess, "run", return_value=subprocess.CompletedProcess([], 0)) as run:
                if works:
                    tool.pair(TARGET)
                else:
                    with self.assertRaisesRegex(RuntimeError, "after restoring"):
                        tool.pair(TARGET)
                run.assert_called_once_with(["blueutil","--pair",TARGET,"000000"], timeout=60)


@unittest.skipUnless(sys.platform == "darwin", "exercises macOS defaults")
class PreferenceTests(unittest.TestCase):
    def test_restores_typed_values_on_socket_close(self):
        # Run the same worker unprivileged in a disposable domain with no system notification.
        for original in (None, ("-bool", "false"), ("-int", "7"), ("-string", "previous"), ("-string", "1")):
            with self.subTest(original=original), tempfile.TemporaryDirectory(dir="/private/tmp") as d:
                domain = str(Path(d) / "preferences")
                lock = str(Path(d) / "worker.lock")
                channel = str(Path(d) / "channel")
                code = tool.ADMIN.replace("/private/var/run/a1016-keyboard-pair.lock", lock).replace("/usr/bin/notifyutil", "/usr/bin/true")
                def defaults(*args):
                    return subprocess.run(["/usr/bin/defaults", *args], text=True, capture_output=True)
                defaults("write", domain, "Unrelated", "-string", "keep").check_returncode()
                if original:
                    defaults("write", domain, tool.KEY, *original).check_returncode()
                kind = defaults("read-type", domain, tool.KEY)
                value = defaults("read", domain, tool.KEY)
                with socket.socket(socket.AF_UNIX) as server:
                    server.bind(channel)
                    server.listen()
                    server.settimeout(5)
                    with subprocess.Popen([sys.executable, "-I", "-c", code, domain, tool.KEY, channel]) as worker:
                        client, _ = server.accept()
                        with client:
                            client.settimeout(5)
                            self.assertEqual(client.recv(1), b"1")
                            self.assertEqual(defaults("read", domain, tool.KEY).stdout, "1\n")
                        self.assertEqual(worker.wait(timeout=5), 0)
                for verb, prior in (("read-type",kind),("read",value)):
                    now = defaults(verb, domain, tool.KEY)
                    self.assertEqual((now.returncode,now.stdout), (prior.returncode,prior.stdout))
                self.assertEqual(defaults("read",domain,"Unrelated").stdout, "keep\n")


if __name__ == "__main__":
    unittest.main()
