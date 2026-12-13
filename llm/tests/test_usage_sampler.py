import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

spec = importlib.util.spec_from_file_location("sample_usage", Path(__file__).resolve().parents[1] / "gui/sample-usage.py")
sampler = importlib.util.module_from_spec(spec)
spec.loader.exec_module(sampler)


class UsageSamplerTests(unittest.TestCase):
    def test_six_rails_and_missing_channel(self):
        with tempfile.TemporaryDirectory() as folder:
            paths = []
            for label in sorted(sampler.RAILS):
                for field, value in [("label", label), ("mv", "5000"), ("ma", "100")]:
                    path = Path(folder) / (label + field)
                    path.write_text(value)
                    paths.append(path)
            self.assertEqual(sampler.rail_watts(paths), 3)
            self.assertIsNone(sampler.rail_watts(paths[:-3]))
            paths[-3].write_text("GPU")
            self.assertIsNone(sampler.rail_watts(paths))

    def test_ram_and_temperatures_use_system_units(self):
        with patch.object(Path, "read_text", return_value="MemTotal: 4096 kB\nMemAvailable: 1024 kB"):
            self.assertEqual(sampler.used_ram_mib(), 3)
        with patch.object(Path, "read_text", return_value="48500"):
            self.assertEqual(sampler.temperature(Path("gpu")), 48.5)
        self.assertIsNone(sampler.temperature(None))
