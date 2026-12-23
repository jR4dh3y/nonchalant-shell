import unittest
from unittest.mock import mock_open, patch

from scripts.system_monitor import SystemMonitor, parse_nvidia_stats


class GpuTests(unittest.TestCase):
    def test_precision_and_unavailable_fields(self):
        mib = 1024**2
        self.assertEqual(parse_nvidia_stats("1, 39.09, 1927, 4096, 210"),
                         (1, 39, 1927 * mib, 4096 * mib, 210))
        self.assertEqual(parse_nvidia_stats("10, 50, 1, 2, 300"),
                         (10, 50, mib, 2 * mib, 300))
        self.assertEqual(parse_nvidia_stats("N/A, [N/A], 15, 128, 210"),
                         (0, -1, 15 * mib, 128 * mib, 210))

    def test_suspended_card_is_not_woken(self):
        monitor = SystemMonitor.__new__(SystemMonitor)
        monitor.gpu_info = [{"vendor": "nvidia", "pci_id": "0000:01:00.0"}]
        with patch.object(monitor, "_get_pci_driver", return_value="nvidia"), \
                patch("os.path.exists", return_value=True), \
                patch("builtins.open", mock_open(read_data="suspended")), \
                patch("subprocess.check_output") as query:
            self.assertEqual(monitor.get_gpu_stats()[1], [-1])
            query.assert_not_called()
