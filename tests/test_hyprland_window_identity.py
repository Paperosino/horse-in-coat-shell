"""Hyprland changed Lua window IDs from integers to hexadecimal strings."""
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class WindowIdentity(unittest.TestCase):
    def test_numeric_and_hexadecimal_ids_share_one_lossless_representation(self):
        module = ROOT / 'shell/assets/hyprland/config/utils/identity.lua'
        program = r'''
local id = dofile(arg[0])
assert(id.hex(0x18000000) == '18000000')
assert(id.hex('18000000') == '18000000')
assert(id.hex('0X000AbC') == 'abc')
assert(id.same(0x18000000, '18000000'))
assert(not id.same(18000000, '18000000'))
assert(not id.same(nil, nil))
assert(not id.same('invalid', 'invalid'))
assert(id.less('f', '10'))
assert(not id.less('10', 'f'))
assert(id.order('18000000') == 0x18000000)
'''
        subprocess.run(['lua', '-e', program, str(module)], check=True)


if __name__ == '__main__':
    unittest.main()
