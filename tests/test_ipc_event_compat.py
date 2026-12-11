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
                subprocess.run(['c++', '-std=c++23', '-I', str(base), '-I', str(ROOT), str(source), '-o', str(binary)], check=True)
                subprocess.run([str(binary)], check=True)


if __name__ == '__main__':
    unittest.main()
