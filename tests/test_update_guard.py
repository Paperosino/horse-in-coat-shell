"""Exercise real archive rotation and boot accounting with a fake package manager."""
import hashlib
import io
import json
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch

SCRIPT = Path(__file__).resolve().parents[1]/"distribution/bin/hics-update-guard"


class UpdateGuard(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.pending = self.root/"pending.json"
        self.previous = self.root/"previous.pkg.tar.zst"
        self.archive = self.root/"current.pkg.tar.zst"
        self.current = "1.0-1"
        self.boot = "one"
        self.messages = ""
        self.plan = "hic-shell 1.0-1"
        self.guard = runpy.run_path(str(SCRIPT))["check"].__globals__
        self.guard.update(ROOT=self.root, PENDING=self.pending, ARCHIVE=self.archive,
                          PREVIOUS=self.previous, installed=lambda:self.current,
                          package=lambda path:path.read_text(), boot=lambda:self.boot,
                          command=self.command)
        self.install = patch.object(subprocess,"run",side_effect=self.transaction)
        self.pacman = self.install.start()
        self.addCleanup(self.install.stop)
        self.remember("")
        self.assertFalse(self.pending.exists())
        self.current = "1.0-2"
        self.remember("1.0-1")

    def command(self, program, *args):
        if program.endswith("/journalctl"):
            self.assertIn("_UID=1000",args)
            return self.messages
        if program.endswith("/vercmp"):
            return "1"
        self.assertEqual(args[:3],("-Up","--print-format","%n %v"))
        return self.plan

    def transaction(self, argv, **kwargs):
        self.assertEqual(argv,["/usr/bin/pacman","-U","--noconfirm","--",str(self.previous)])
        self.current="1.0-1"

    def remember(self, old):
        raw=self.current.encode()
        with patch("sys.stdin") as stream:
            stream.buffer=io.BytesIO(raw)
            self.guard["remember"](hashlib.sha256(raw).hexdigest(), old, 1000)

    def step(self, boot, messages=""):
        self.boot=boot
        self.messages=messages
        self.guard["check"]()

    def failures(self):
        self.step("one")
        self.step("two")
        self.step("three","hics-health 1.0-2 failed")
        self.step("three","hics-health 1.0-2 failed")
        self.assertEqual(json.loads(self.pending.read_text())["failures"],1)
        self.pacman.assert_not_called()

    def test_two_failed_boots_then_single_rollback(self):
        self.failures()
        self.step("four","hics-health 1.0-2 failed")
        self.step("five")
        self.pacman.assert_called_once()
        self.assertEqual(self.archive.read_text(),"1.0-1")
        self.assertFalse(self.pending.exists())

    def test_unrelated_or_missing_journal_and_success_after_recovery(self):
        self.step("two")
        self.step("three","hics-health 0.9 failed")
        self.step("four")
        self.assertEqual(json.loads(self.pending.read_text())["failures"],0)
        self.step("five","hics-health 1.0-2 failed\nhics-health 1.0-2 ready")
        self.pacman.assert_not_called()
        self.assertFalse(self.pending.exists())

    def test_tampered_archive_is_never_installed(self):
        self.failures()
        self.previous.write_bytes(b"altered")
        with self.assertRaises(ValueError):
            self.step("four","hics-health 1.0-2 failed")
        self.assertTrue(self.pending.exists())
        self.pacman.assert_not_called()

    def test_extra_dependency_aborts_and_retries_later(self):
        self.failures()
        self.plan+="\nother 2"
        with self.assertRaises(ValueError):
            self.step("four","hics-health 1.0-2 failed")
        self.pacman.assert_not_called()
        self.plan="hic-shell 1.0-1"
        self.step("five")
        self.pacman.assert_called_once()

    def test_manual_upgrade_invalidates_pending(self):
        self.current="1.0-3"
        self.step("two")
        self.assertFalse(self.pending.exists())
        self.pacman.assert_not_called()

    def test_recovery_after_postponed_rollback_cancels_retry(self):
        self.failures()
        self.plan+="\nother 2"
        with self.assertRaises(ValueError):
            self.step("four","hics-health 1.0-2 failed")
        self.plan="hic-shell 1.0-1"
        self.step("five","hics-health 1.0-2 ready")
        self.pacman.assert_not_called()
        self.assertFalse(self.pending.exists())

    def test_seed_refuses_wrong_version(self):
        with patch("sys.stdin") as stream:
            raw=b"0.9-1"
            stream.buffer=io.BytesIO(raw)
            with self.assertRaises(ValueError):
                self.guard["remember"](hashlib.sha256(raw).hexdigest(),"1.0-1",1000,seed=True)
        self.assertEqual(self.archive.read_text(),"1.0-2")

    def snapshot_fixture(self):
        snaps = self.root/"snapshots"
        efi = self.root/"efi"
        efi.mkdir()
        self.guard.update(SNAPS=snaps,EFI=efi,OVERRIDE=self.root/"units/override.conf")
        def variable(key,value):
            (efi/(key+self.guard["GUID"])).write_bytes(bytes(4)+(value+"\0").encode("utf-16-le"))
        variable("LoaderInfo","Limine 12.11.3")
        variable("LoaderEntrySelected","CachyOS.linux-cachyos")
        self.entry="CachyOS.Snapshots.634-----2026-12-13-05-01-47.linux-cachyos"
        variable("LoaderEntries",self.entry+"-lts\0"+self.entry+"\0"+self.entry.replace("634","6340"))
        for number,release,meta in (("634","1.0-1","<type>pre</type>"),
                                    ("635","1.0-2","<type>post</type><pre_num>634</pre_num>")):
            folder=snaps/number
            db=folder/"snapshot/var/lib/pacman/local"/("hic-shell-"+release)
            db.mkdir(parents=True)
            (db/"desc").touch()
            (folder/"info.xml").write_text("<snapshot>"+meta+"</snapshot>")
        self.calls=[]
        def command(program,*args,**kwargs):
            if program.endswith("/btrfs"):
                return "ro=true" if args[0]=="property" else "UUID: 12345678-1234-1234-1234-123456789012"
            if program.endswith("/bootctl"):
                self.calls.append(args)
                variable("LoaderEntryOneShot",args[1])
                return ""
            return self.command(program,*args)
        self.guard["command"]=command
        record=json.loads(self.pending.read_text())
        record["snapshot"]=self.guard["find_snapshot"](1,record["from"],record["to"])
        self.assertEqual(record["snapshot"]["number"],"634")
        self.guard["save"](self.pending,record)
        self.failures()
        self.step("four","hics-health 1.0-2 failed")
        self.assertTrue(self.guard["OVERRIDE"].exists())
        return variable

    def test_snapshot_only_after_failed_package_recovery(self):
        self.snapshot_fixture()
        self.step("four","hics-health 1.0-1 failed")
        self.step("five","hics-health 1.0-2 failed")
        self.assertFalse(self.calls)
        self.step("six","hics-health 1.0-1 failed")
        self.assertEqual(self.calls,[("set-oneshot",self.entry)])
        self.assertFalse(self.pending.exists())
        self.assertFalse(self.guard["OVERRIDE"].exists())
        self.pacman.assert_called_once()

    def test_no_override_of_existing_one_shot(self):
        variable=self.snapshot_fixture()
        variable("LoaderEntryOneShot","another-os")
        with self.assertRaisesRegex(ValueError,"Another one-shot"):
            self.step("five","hics-health 1.0-1 failed")
        self.assertFalse(self.calls)

    def test_missing_snapshot_does_not_select_a_neighbour(self):
        variable=self.snapshot_fixture()
        variable("LoaderEntries",self.entry.replace("634","6340"))
        with self.assertRaisesRegex(ValueError,"unique"):
            self.step("five","hics-health 1.0-1 failed")
        self.assertFalse(self.calls)

    def test_healthy_previous_release_disarms_snapshot(self):
        self.snapshot_fixture()
        self.step("five","hics-health 1.0-1 ready")
        self.assertFalse(self.calls)
        self.assertFalse(self.pending.exists())
        self.assertFalse(self.guard["OVERRIDE"].exists())
