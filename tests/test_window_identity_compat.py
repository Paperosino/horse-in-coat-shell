"""The version adapter names the same window facts on both compositor APIs.

The adapter includes real compositor headers, so this test compiles a probe
against the installed tree and asserts the adapter's surface stays available in
whichever ABI shape that tree provides.
"""
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
INCLUDE_DIRS = ('/usr/include/hyprland/protocols', '/usr/include/hyprland', '/usr/include/pixman-1', '/usr/include/libdrm')


def installed_headers():
    return (Path(INCLUDE_DIRS[1]) / 'src').is_dir()


class WindowIdentityAdapter(unittest.TestCase):
    def test_adapter_compiles_against_the_installed_api(self):
        if not installed_headers():
            self.skipTest('Hyprland development headers are not installed')
        probe = r'''
#include "native/window-compat.hpp"
// Every call the plugins make must exist in the adapter for this ABI.
template <class W> void exercise(const W& window) {
    (void)hics::window::stableID(window);
    (void)hics::window::floating(window);
    (void)hics::window::x11(window);
    (void)hics::window::pinned(window);
    (void)hics::window::appID(window);
    (void)hics::window::title(window);
    (void)hics::window::rounding(window);
    (void)hics::window::borderSize(window);
    (void)hics::window::floatingOffset(window);
    (void)hics::window::popupHead(window);
    (void)hics::window::decorations(window);
}
int main() {
    using Probe = void (*)(const PHLWINDOW&);
    Probe probe = &exercise<PHLWINDOW>;
    (void)probe;
    return 0;
}
'''
        with tempfile.TemporaryDirectory() as directory:
            source = Path(directory) / 'probe.cpp'
            source.write_text(probe)
            command = ['c++', '-std=c++23', '-fsyntax-only', '-I', str(ROOT)]
            for directory_path in INCLUDE_DIRS:
                command += ['-isystem', directory_path]
            result = subprocess.run(command + [str(source)], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
            self.assertEqual(result.returncode, 0, result.stdout)


if __name__ == '__main__':
    unittest.main()