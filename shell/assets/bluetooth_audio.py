"""Manage only the explicitly enabled hics WirePlumber user drop-in."""
import os
from pathlib import Path
import sys
from feature_common import CONFIG, output

PROFILE = b"""# hics Bluetooth audio
monitor.bluez.properties = {
  bluez5.codecs = [ ldac aptx_hd aptx sbc_xq aac sbc ]
  bluez5.enable-sbc-xq = true
  bluez5.enable-msbc = true
  bluez5.enable-hw-volume = true
  bluez5.hfphsp-backend = "native"
}
"""


def configure(path: Path, action: str):
    if os.path.lexists(path):
        if path.is_symlink() or not path.is_file() or path.stat().st_size != len(PROFILE) or path.read_bytes() != PROFILE:
            raise ValueError("Existing custom WirePlumber configuration: " + str(path))
        if action == "disable":
            path.unlink()
    elif action == "enable":
        path.parent.mkdir(parents=True, exist_ok=True)
        with path.open("xb") as stream:
            stream.write(PROFILE)
    return {"enabled": path.exists()}


if __name__ == "__main__":
    try:
        output(configure(CONFIG.parent/"wireplumber/wireplumber.conf.d/75-hics-bluetooth.conf", sys.argv[1]))
    except (OSError, ValueError) as error:
        output({"error": str(error)})
