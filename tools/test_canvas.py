"""Run with python -B tools/test_canvas.py. No SDK or game assets required."""

import contextlib
import io
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import canvas


class OverlayTest(unittest.TestCase):
    existing = "Development/Src/Example/Classes/Example.uc"
    added = "Development/Src/Example/Classes/Panel.uc"
    config = "UDKGame/Config/DefaultRenegadeX.ini"

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.repo, self.sdk = self.root / "source", self.root / "sdk"
        self.manifest = self.root / "canvas-files.json"
        self.originals = {
            self.existing: b"class Example extends HUD;\r\n// original\r\n",
            self.config: b"[Example]\nEnabled=False",
        }
        self.overlay = {
            self.existing: b"class Example extends HUD;\n// updated\n",
            self.added: b"class Panel extends Object;\n",
            self.config: b"[Example]\nEnabled=True",
        }
        for root, files in ((self.repo, self.overlay), (self.sdk, self.originals)):
            for name, data in files.items():
                (root / name).parent.mkdir(exist_ok=True, parents=True)
                (root / name).write_bytes(data)
        hashes = {name: canvas.digest(data) for name, data in self.originals.items()}
        hashes[self.added] = None
        self.manifest.write_text(json.dumps(hashes), encoding="utf-8")
        redirect = contextlib.redirect_stdout(io.StringIO())
        redirect.__enter__()
        self.addCleanup(redirect.__exit__, None, None, None)
        mock = patch.multiple(canvas, ROOT=self.repo, MANIFEST=self.manifest)
        mock.start()
        self.addCleanup(mock.stop)

    def snapshot(self):
        return {p.relative_to(self.sdk).as_posix(): p.read_bytes()
                for p in self.sdk.rglob("*") if p.is_file()}

    def test_install_twice(self):
        (self.sdk / "unrelated").write_bytes(b"leave alone")
        canvas.install(canvas.plan(self.sdk))
        self.assertEqual(canvas.plan(self.sdk), [])
        files = self.snapshot()
        self.assertEqual(files.pop("unrelated"), b"leave alone")
        self.assertEqual(files[self.config], self.overlay[self.config])
        self.assertIn(b"\r\n", files[self.existing])
        self.assertIn(b"\r\n", files[self.added])
        self.assertEqual({p: canvas.normalized(b) for p, b in files.items()}, self.overlay)

    def test_existing_local_file_blocks_every_change(self):
        (self.sdk / self.added).write_bytes(b"personal changes")
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, "conflicts"):
            canvas.install(canvas.plan(self.sdk))
        self.assertEqual(self.snapshot(), before)

    def test_missing_source(self):
        (self.sdk / self.config).unlink()
        with self.assertRaisesRegex(ValueError, "Missing"):
            canvas.plan(self.sdk)

    def test_change_during_install_rolls_back(self):
        plan = canvas.plan(self.sdk)
        (self.sdk / self.added).write_bytes(b"concurrent edit")
        before = self.snapshot()
        with self.assertRaisesRegex(ValueError, "Changed after check"):
            canvas.install(plan)
        self.assertEqual(self.snapshot(), before)

    def test_path_escape_rejected(self):
        for name in ("Development/Src/../../outside.uc", "Binaries/Win64/UDK.exe",
                     "C:/sandbox/x.uc", "Development/Src/Class.uc:stream.uc"):
            self.manifest.write_text(json.dumps({name: None}), encoding="utf-8")
            with self.assertRaisesRegex(ValueError, "Unexpected"):
                canvas.plan(self.sdk)

    def test_reproducible_zip(self):
        (self.repo / "unrelated").write_bytes(b"unexpected")
        first, second = self.root / "first.zip", self.root / "second.zip"
        canvas.bundle(first)
        canvas.bundle(second)
        self.assertEqual(first.read_bytes(), second.read_bytes())
        with self.assertRaises(FileExistsError):
            canvas.bundle(first)
        with zipfile.ZipFile(first) as archive:
            self.assertEqual({p: canvas.normalized(archive.read(p))
                              for p in archive.namelist()}, self.overlay)

    @unittest.skipUnless(shutil.which("git"), "Git unavailable")
    def test_apply_patch_with_mixed_endings_and_missing_final_newline(self):
        diff = self.root / "delta.patch"
        canvas.patch(diff, canvas.plan(self.sdk, pristine=True))
        subprocess.run(["git", "apply", "--whitespace=nowarn", str(diff)],
                       cwd=self.sdk, check=True)
        self.assertEqual(canvas.plan(self.sdk), [])
        with self.assertRaises(ValueError):
            canvas.plan(self.sdk, pristine=True)


if __name__ == "__main__":
    unittest.main()
