"""Exercise the Socket2 adapter against both supported Hyprland interfaces."""
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class SocketEventAdapter(unittest.TestCase):
    def test_event_and_null_manager(self):
        for modern in (False, True):
            with self.subTest(modern=modern), tempfile.TemporaryDirectory() as directory:
                base = Path(directory)
                include = base / ("hyprland/src/ipc/s2/S2.hpp" if modern else "hyprland/src/managers/EventManager.hpp")
                include.parent.mkdir(parents=True)
                if not modern:
                    (base / 'hyprland/src/ipc/s2/S2.hpp').parent.mkdir(parents=True, exist_ok=True)
                    (base / 'hyprland/src/ipc/s2/S2.hpp').write_text('#pragma once\n')
                # Version selection keys off a header only 0.57 provides, so the
                # synthetic tree states which API it is simulating. The legacy
                # case also shadows the header lookup, because the real installed
                # tree provides the 0.57 headers this test must not pick up.
                marker = base / 'hyprland/src/desktop/view/window/WindowMetadata.hpp'
                if modern:
                    marker.parent.mkdir(parents=True, exist_ok=True)
                    marker.write_text('#pragma once\n')

                common = '''#include <string>
struct Event { std::string event, data; };
struct Sink { Event last; void postEvent(Event e) { last = e; } };
inline Sink instance; inline Sink* active = nullptr;
'''
                if modern:
                    common += 'namespace IPC::Socket2 { inline Sink*& sock() { return active; } }\n'
                else:
                    common += 'inline Sink*& g_pEventManager = active;\n'
                include.write_text(common)
                source = base / 'test.cpp'
                source.write_text('''#include "native/ipc-event.hpp"
#include <cassert>
int main() {
 hics::ipc::post("ignored", "no sink");
 active = &instance;
 hics::ipc::post("hics_workarea", "payload");
 assert(instance.last.event == "hics_workarea" && instance.last.data == "payload");
}
''')
                binary = base / 'test'
                # Select the simulated API explicitly: the installed headers are
                # 0.57, so detection alone can only ever pick the modern branch.
                command = ['c++', '-std=c++23', '-I', str(base), '-I', str(ROOT),
                           '-DHICS_HYPRLAND_API=' + ('057' if modern else '056'), str(source), '-o', str(binary)]
                result = subprocess.run(command, capture_output=True, text=True)
                self.assertEqual(result.returncode, 0, result.stderr)
                subprocess.run([str(binary)], check=True)


if __name__ == '__main__':
    unittest.main()
