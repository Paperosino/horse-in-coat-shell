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
#include <memory>
struct Metadata { std::string a="app", b="first-app", c="title", d="first-title"; uint64_t stableID() const { return 0x1234; } const std::string& appID() const { return a; } const std::string& initialAppID() const { return b; } const std::string& title() const { return c; } const std::string& initialTitle() const { return d; } };
namespace Desktop::View { constexpr int WINDOW_STATE_PINNED = 1; }
struct Backend { bool flag = true; bool isX11() const { return flag; } };
struct Grouping { std::shared_ptr<int> value = std::make_shared<int>(42); const auto& group() const { return value; } };
struct Presentation { float rounding() { return 12; } float roundingPower() { return 2; } int borderSize() const { return 3; } };
struct Window { bool floating = true; int m_state = 1; Backend value; Metadata meta; Grouping membership; Presentation p; auto& presentation() { return p; } const auto& grouping() const { return membership; } const Metadata& metadata() const { return meta; } bool isFloating() const { return floating; } Backend backend() const { return value; } };
''')
                    (folder / 'WindowMetadata.hpp').write_text('#pragma once\n')
                    (folder / 'WindowGroupMembership.hpp').write_text('#pragma once\n')
                    (folder / 'WindowPresentation.hpp').write_text('#pragma once\n')
                    workspace = base / 'hyprland/src/workspace/HLWorkspace.hpp'
                    workspace.parent.mkdir(parents=True)
                    workspace.write_text('#pragma once\nnamespace Workspace { enum class eWorkspaceType { NORMAL, SPECIAL }; }\nstruct TestWorkspace { Workspace::eWorkspaceType kind=Workspace::eWorkspaceType::SPECIAL; auto type() const { return kind; } };\n')
                else:
                    folder = base / 'hyprland/src/desktop/view'
                    folder.mkdir(parents=True)
                    (folder / 'Window.hpp').write_text('#pragma once\n#include <cstdint>\n#include <string>\n#include <memory>\nstruct Window { uint64_t m_stableID = 0x1234; bool m_isFloating = true; bool m_isX11 = true; bool m_pinned = true; std::shared_ptr<int> m_group=std::make_shared<int>(42); std::string m_class="app", m_initialClass="first-app", m_title="title", m_initialTitle="first-title"; float rounding() { return 12; } float roundingPower() { return 2; } int getRealBorderSize() const { return 3; } };\n')
                    (folder.parent / 'Workspace.hpp').write_text('#pragma once\nstruct TestWorkspace { bool m_isSpecialWorkspace = true; };\n')
                source = base / 'test.cpp'
                source.write_text('''#include "native/window-compat.hpp"
#include <cassert>
int main() {
 Window w; assert(hics::window::stableID(&w) == 0x1234); assert(hics::window::floating(&w)); assert(hics::window::x11(&w)); assert(hics::window::pinned(&w));
 assert(hics::window::appID(&w) == "app"); assert(hics::window::initialAppID(&w) == "first-app"); assert(hics::window::title(&w) == "title"); assert(hics::window::initialTitle(&w) == "first-title");
 TestWorkspace ws; assert(hics::window::specialWorkspace(&ws)); assert(*hics::window::group(&w) == 42);
 assert(hics::window::rounding(&w) == 12); assert(hics::window::roundingPower(&w) == 2); assert(hics::window::borderSize(&w) == 3);
#if __has_include(<hyprland/src/desktop/view/window/WindowMetadata.hpp>)
 ws.kind = Workspace::eWorkspaceType::NORMAL; w.membership.value.reset();
 w.floating = false; w.value.flag = false; w.m_state = 0;
#else
 ws.m_isSpecialWorkspace = false; w.m_group.reset();
 w.m_isFloating = false; w.m_isX11 = false; w.m_pinned = false;
#endif
 assert(!hics::window::specialWorkspace(&ws)); assert(!hics::window::group(&w));
 assert(!hics::window::floating(&w)); assert(!hics::window::x11(&w)); assert(!hics::window::pinned(&w));
}
''')
                binary = base / 'test'
                subprocess.run(['c++', '-std=c++23', '-I', str(base), '-I', str(ROOT), str(source), '-o', str(binary)], check=True)
                subprocess.run([str(binary)], check=True)


if __name__ == '__main__':
    unittest.main()
