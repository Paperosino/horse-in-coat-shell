import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
from PIL import Image
from shell.assets import stage


class StageTest(unittest.TestCase):
    def test_atomic_manual_overlay(self):
        with tempfile.TemporaryDirectory() as tmp, patch.multiple(stage, HOME=Path(tmp), CONFIG=Path(tmp)):
            manual = Path(tmp)/"overlay.png"
            img = Image.new("RGBA", (32, 32))
            img.putpixel((10, 10), (255, 0, 0, 255))
            img.save(manual)
            stage.change("DP-1", "scene", False, str(manual), "set")
            path = Path(tmp)/"stage.json"
            before = path.read_bytes()
            self.assertIn("subject.png", json.loads(before)["DP-1"]["subject"])
            self.assertEqual(Image.open(next(Path(tmp).glob("Pictures/Stage/*/subject.png"))).getpixel((10,10)), (255,0,0,255))
            with self.assertRaises(ValueError):
                stage.change("DP-1", "scene", False, "/missing", "set")
            self.assertEqual(path.read_bytes(), before)
            stage.change("DP-1", "", False, "", "clear")
            self.assertEqual(json.loads(path.read_bytes()), {})
