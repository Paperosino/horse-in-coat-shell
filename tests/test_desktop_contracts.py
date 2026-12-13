"""Use actual Qt DOM data to distinguish assignments and interceptors."""
from pathlib import Path
import tempfile
import unittest
from tests.desktop_contracts import check_dom


class Bindings(unittest.TestCase):
    def test_duplicate_in_nested_object_and_legal_behavior(self):
        with tempfile.TemporaryDirectory() as tmp:
            page = Path(tmp)/"Page.qml"
            page.write_text("import QtQuick\nItem { x:1; Behavior on x { NumberAnimation {} } Item { x:1; x:2 } }")
            with self.assertRaisesRegex(ValueError, "duplicate binding x"):
                check_dom([str(page)])
            page.write_text("import QtQuick\nItem { x:1; Behavior on x { NumberAnimation {} } Item { x:1 } }")
            check_dom([str(page)])

    def test_settings_switches_read_checked_instead_of_signal_argument(self):
        # Qt AbstractButton.toggled() has no parameters, including in ToggleRow.
        pages = Path(__file__).resolve().parents[1]/"shell/modules/nexus"
        for page in pages.rglob("*.qml"):
            self.assertNotRegex(page.read_text(), r"\bonToggled\s*:\s*(?:function\s*\(\s*\w+|\(?\s*\w+\s*\)?\s*=>)", str(page))
