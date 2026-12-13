import json
from pathlib import Path
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"shell/assets"))
import cast_privacy as cast


class PrivacyTest(unittest.TestCase):
    def setUp(self):
        temp=tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        cfg=Path(temp.name)
        self.path=cfg/"cast-privacy.json"
        fake=patch.multiple(cast,CONFIG=cfg,FILE=self.path,ctl=self.ctl)
        fake.start()
        self.addCleanup(fake.stop)
        self.reject=False

    def ctl(self,*args):
        if args[0]=="configerrors":return ""
        if args[0]=="-j":return "[]" if args[1]=="clients" else '{"class":"org.App"}'
        if " or " in args[1]:return "!"
        if self.reject:
            self.reject=False
            return "error"
        return "true"

    def test_rollback(self):
        self.reject=True
        with self.assertRaises(ValueError):cast.update("app","add")
        self.assertFalse(self.path.exists())
        cast.update("app","add")
        before=self.path.read_bytes()
        self.reject=True
        with self.assertRaises(ValueError):cast.update("off")
        self.assertEqual(self.path.read_bytes(),before)

    def test_lifecycle(self):
        cast.update("app","toggle")
        before=self.path.read_bytes()
        self.assertEqual(cast.update("show")["shown"],"org.App")
        self.assertEqual(self.path.read_bytes(),before)
        self.assertFalse(cast.update("app","remove")["apps"][0]["hidden"])
        self.assertEqual(cast.update("app","forget")["apps"],[])
        for name in ('x.*','bad"','a\nb'):
            with self.assertRaises(ValueError):cast.update("app","add",name)
