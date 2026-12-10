from __future__ import annotations

import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest


class CliEncodingTests(unittest.TestCase):
    """The CLI must survive consoles that cannot encode Chinese (English Windows, CI)."""

    def _run(self, arguments: list[str], env: dict[str, str]) -> subprocess.CompletedProcess[bytes]:
        return subprocess.run(arguments, capture_output=True, env=env, check=False)

    def test_commands_survive_a_console_that_cannot_encode_chinese(self) -> None:
        repository = Path(__file__).resolve().parents[1]
        env = dict(os.environ)
        env["PYTHONPATH"] = str(repository / "src")
        env["PYTHONIOENCODING"] = "cp1252"

        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory) / "notepad.json"
            common = ["--data", str(data), "--session", "smoke"]

            created = self._run([sys.executable, "-m", "chat_notepad", "goal", "中文目标", *common], env)
            self.assertEqual(created.returncode, 0, created.stderr.decode("utf-8", "replace"))

            listed = self._run([sys.executable, "-m", "chat_notepad", "list", *common], env)
            self.assertEqual(listed.returncode, 0, listed.stderr.decode("utf-8", "replace"))
            self.assertEqual(listed.stderr, b"")

    def test_piped_output_is_utf8(self) -> None:
        """Piped readers (the DSH plugin, editors, CI) must receive UTF-8, not the local code page."""
        repository = Path(__file__).resolve().parents[1]
        env = dict(os.environ)
        env["PYTHONPATH"] = str(repository / "src")
        env["PYTHONIOENCODING"] = "cp1252"

        with tempfile.TemporaryDirectory() as directory:
            data = Path(directory) / "notepad.json"
            common = ["--data", str(data), "--session", "piped"]

            created = self._run([sys.executable, "-m", "chat_notepad", "goal", "中文目标", *common], env)
            self.assertEqual(created.returncode, 0, created.stderr.decode("utf-8", "replace"))

            listed = self._run([sys.executable, "-m", "chat_notepad", "list", *common], env)
            self.assertEqual(listed.returncode, 0, listed.stderr.decode("utf-8", "replace"))
            # Decoding as UTF-8 is the assertion: a GBK byte stream would raise or produce 乱码.
            self.assertIn("中文目标", listed.stdout.decode("utf-8"))


if __name__ == "__main__":
    unittest.main()
