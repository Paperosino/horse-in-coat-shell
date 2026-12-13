import tempfile
import unittest
from pathlib import Path

from tests.perf_baseline import package_energy, package_watts


class EnergyCounters(unittest.TestCase):
    def test_package_only_and_one_wrap(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for name in ("intel-rapl:0", "intel-rapl:0:1"):
                zone = root / name
                zone.mkdir()
                (zone/"energy_uj").write_text("9000000")
                (zone/"max_energy_range_uj").write_text("10000000")
            first = package_energy(root)
            self.assertEqual(list(first), ["intel-rapl:0"])
            (root/"intel-rapl:0/energy_uj").write_text("3000000")
            self.assertEqual(package_watts(first, package_energy(root), 2), {"intel-rapl:0": 2})
            self.assertIsNone(package_watts(first, {}, 2))
            self.assertIsNone(package_watts(first, {"intel-rapl:0": (1, 99)}, 2))

    def test_successful_execs_exclude_failed_attempts(self):
        from tests.perf_baseline import exec_count
        self.assertEqual(exec_count("5 2 execve\n1 execveat\n6 2 total"),4)
        self.assertEqual(exec_count(""),0)

    def test_short_lived_processes_under_tracing(self):
        import shutil
        import subprocess
        from tests.perf_baseline import exec_count
        if not shutil.which("strace"):
            self.skipTest("strace unavailable")
        proc = subprocess.run(["strace","-qq","-f","-c","-U","calls,errors,name",
                               "-e","trace=execve,execveat","/bin/sh","-c",
                               "/bin/true; /bin/true; /bin/true"],
                              capture_output=True, text=True, timeout=4, check=True)
        self.assertEqual(exec_count(proc.stderr),4)
