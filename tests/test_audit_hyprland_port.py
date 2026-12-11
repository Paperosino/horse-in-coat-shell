import unittest
from audit_hyprland_port import syntax_command, target_sources


class PortAudit(unittest.TestCase):
    def test_syntax_probe_cannot_write_existing_build_outputs(self):
        args = syntax_command("c++ -MD -MT old.o -MF old.d -o old.o -c source.cpp")
        self.assertEqual(args, ["c++", "-c", "source.cpp", "-fsyntax-only", "-fmax-errors=5"])

    def test_selects_all_target_sources_without_its_dependencies(self):
        commands = [
            "c++ -MT CMakeFiles/hics-bars.dir/one.cpp.o -c /src/one.cpp",
            "c++ -MT CMakeFiles/hics-bars.dir/two.cpp.o -c /src/two.cpp",
            "c++ -MT CMakeFiles/hics-motion.dir/other.cpp.o -c /src/other.cpp",
            "c++ -o hics-bars.so one.o two.o",
        ]
        self.assertEqual([source for source, _ in target_sources(commands, "hics-bars")],
                         ["/src/one.cpp", "/src/two.cpp"])


if __name__ == "__main__":
    unittest.main()
