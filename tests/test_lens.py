import base64
import io
import re
import sys
import tempfile
import unittest
from pathlib import Path
from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"shell/assets"))
import ocr


class LensTest(unittest.TestCase):
    def test_browser_form_contains_selection(self):
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/"private-name.png"
            fixture=Image.new("RGB",(2400,800),"red")
            fixture.paste("blue",(1200,0,2400,800))
            fixture.save(path)
            form=ocr.lens_form(path)
            self.assertNotIn(path.name.encode(),form)
            self.assertIn(b'encoded_image',form)
            self.assertIn(b'1200,400',form)
            data=base64.b64decode(re.search(rb'atob\("([^"]+)"',form)[1])
            with Image.open(io.BytesIO(data)) as image:
                self.assertEqual(image.size,(1200,400))
                self.assertGreater(image.getpixel((100,100))[0],240)
                self.assertGreater(image.getpixel((900,100))[2],240)
