import unittest
from audit_hyprland_port import syntax_command


class PortAudit(unittest.TestCase):
    def test_syntax_probe_cannot_write_existing_build_outputs(self):
        args = syntax_command("c++ -MD -MT old.o -MF old.d -o old.o -c source.cpp")
        self.assertEqual(args, ["c++", "-c", "source.cpp", "-fsyntax-only", "-fmax-errors=5"])


if __name__ == "__main__":
    unittest.main()
