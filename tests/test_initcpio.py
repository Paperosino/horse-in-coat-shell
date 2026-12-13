import subprocess
import unittest
from pathlib import Path

HOOKS = Path(__file__).resolve().parents[1]/"distribution/initcpio/install"


class InitcpioHooks(unittest.TestCase):
    def test_trim_requires_working_nvidia_and_blacklist(self):
        for policy, available, trim in (("blacklist nouveau",0,True),("blacklist nouveau",1,False),
                                         ("blacklist nouveau_extra",0,False),("",0,False)):
            run = subprocess.run(["bash","-eu","-c", """
                source "$1"
                KERNELVERSION=test
                declare -A _autodetect_cache=([nouveau]=1 [nvidia]=1 [i915]=1)
                fixture_policy=$2
                status=$3
                modprobe() { echo "$fixture_policy"; }
                modinfo() { return "$status"; }
                add_module() { [[ $1 == nvidia ]]; }
                build
                [[ -n ${_autodetect_cache[i915]} ]]
                echo "${_autodetect_cache[nouveau]:-omitted}"
            ""","fixture",HOOKS/"hics-gpu-trim",policy,str(available)],check=True,text=True,capture_output=True)
            self.assertEqual(run.stdout.strip(),"omitted" if trim else "1")

    def test_console_runtime_selection(self):
        for systemd in (False,True):
            run=subprocess.run(["bash","-eu","-c", """
                source "$1"
                add_binary() { echo "$1"; }
                add_file() { echo "$1"; }
                add_symlink() { echo "$1"; }
                add_runscript() { echo busybox; }
                if [[ $2 == yes ]]; then add_systemd_unit() { :; }; fi
                build
            ""","fixture",HOOKS/"hics-console-keys","yes" if systemd else "no"],text=True,capture_output=True,check=True)
            self.assertIn("setleds",run.stdout)
            self.assertEqual("busybox" in run.stdout,not systemd)
            self.assertEqual("sysinit.target.wants" in run.stdout,systemd)
