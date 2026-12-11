"""The version adapter preserves compositor-provided stable window IDs."""
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class WindowIdentityAdapter(unittest.TestCase):
    def test_both_window_apis(self):
        for modern in (False, True):
            with self.subTest(modern=modern), tempfile.TemporaryDirectory() as directory:
                base = Path(directory)
                if modern:
                    folder = base / 'hyprland/src/desktop/view/window'
                    folder.mkdir(parents=True)
                    (folder / 'Window.hpp').write_text('''#pragma once
#include <cstdint>
#include <string>
struct Metadata { std::string a="app", b="first-app", c="title", d="first-title"; uint64_t stableID() const { return 0x1234; } const std::string& appID() const { return a; } const std::string& initialAppID() const { return b; } const std::string& title() const { return c; } const std::string& initialTitle() const { return d; } };
namespace Desktop::View { constexpr int WINDOW_STATE_PINNED = 1; }
struct Backend { bool flag = true; bool isX11() const { return flag; } };
struct Window { bool floating = true; int m_state = 1; Backend value; Metadata meta; const Metadata& metadata() const { return meta; } bool isFloating() const { return floating; } Backend backend() const { return value; } };
''')
                    (folder / 'WindowMetadata.hpp').write_text('#pragma once\n')
                else:
                    folder = base / 'hyprland/src/desktop/view'
                    folder.mkdir(parents=True)
                    (folder / 'Window.hpp').write_text('#pragma once\n#include <cstdint>\n#include <string>\nstruct Window { uint64_t m_stableID = 0x1234; bool m_isFloating = true; bool m_isX11 = true; bool m_pinned = true; std::string m_class="app", m_initialClass="first-app", m_title="title", m_initialTitle="first-title"; };\n')
                source = base / 'test.cpp'
                source.write_text('''#include "native/window-compat.hpp"
#include <cassert>
int main() {
 Window w; assert(hics::window::stableID(&w) == 0x1234); assert(hics::window::floating(&w)); assert(hics::window::x11(&w)); assert(hics::window::pinned(&w));
 assert(hics::window::appID(&w) == "app"); assert(hics::window::initialAppID(&w) == "first-app"); assert(hics::window::title(&w) == "title"); assert(hics::window::initialTitle(&w) == "first-title");
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
 w.floating = false; w.value.flag = false; w.m_state = 0;
#else
 w.m_isFloating = false; w.m_isX11 = false; w.m_pinned = false;
#endif
 assert(!hics::window::floating(&w)); assert(!hics::window::x11(&w)); assert(!hics::window::pinned(&w));
}
''')
                binary = base / 'test'
                subprocess.run(['c++', '-std=c++23', '-I', str(base), '-I', str(ROOT), str(source), '-o', str(binary)], check=True)
                subprocess.run([str(binary)], check=True)


if __name__ == '__main__':
    unittest.main()
