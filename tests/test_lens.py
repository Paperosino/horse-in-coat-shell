import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"shell/assets"))
import ocr


class LensTest(unittest.TestCase):
    @patch("ocr.open_browser",return_value=0)
    @patch("http.client.HTTPSConnection")
    def test_only_opens_results(self, connection, browser):
        with tempfile.TemporaryDirectory() as directory:
            path=Path(directory)/"private-name.png"
            from PIL import Image
            Image.new("RGB",(2400,800)).save(path)
            conn=connection.return_value
            response=conn.getresponse.return_value
            response.status=303
            response.getheader.return_value="/search?p=example"
            sent=[]
            conn.send.side_effect=lambda obj: sent.append(obj if isinstance(obj,bytes) else obj.read())
            self.assertEqual(ocr.lens_upload(path),0)
            browser.assert_called_once_with("https://lens.google.com/search?p=example")
            self.assertTrue(sent[1].startswith(b"\xff\xd8"))
            self.assertIn(b"1200,400",sent[2])
            self.assertNotIn(path.name.encode(),b"".join(sent))
            for target in ("https://example.org/search?p=x","/consent",None):
                response.getheader.return_value=target
                self.assertEqual(ocr.lens_upload(path),10)
            self.assertEqual(browser.call_count,1)
