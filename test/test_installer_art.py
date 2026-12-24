import importlib.util
from pathlib import Path
import struct
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parents[1] / "scripts/create_installer_art.py"
SPEC = importlib.util.spec_from_file_location("pulse_installer_art", SCRIPT)
ART = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ART)


class InstallerArtworkTest(unittest.TestCase):
    def test_wizard_bitmaps_have_expected_dimensions_and_bmp_header(self):
        with tempfile.TemporaryDirectory() as folder:
            large = Path(folder) / "wizard.bmp"
            small = Path(folder) / "small.bmp"
            ART.make_bmp(large, 164, 314)
            ART.make_bmp(small, 55, 55, small=True)

            for path, expected in ((large, (164, 314)), (small, (55, 55))):
                data = path.read_bytes()
                self.assertEqual(data[:2], b"BM")
                width, height = struct.unpack_from("<ii", data, 18)
                self.assertEqual((width, height), expected)
                self.assertEqual(struct.unpack_from("<H", data, 28)[0], 24)
                self.assertEqual(struct.unpack_from("<I", data, 2)[0], len(data))


if __name__ == "__main__":
    unittest.main()
