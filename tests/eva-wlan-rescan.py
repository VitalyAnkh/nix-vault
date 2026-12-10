import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


class WlanRescan(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.bus = Path(tmp.name) / "bus"
        self.port = self.bus / "device"
        self.slot = self.port / "0000:0e:00.0"
        self.state = Path(tmp.name) / "state"
        self.state.mkdir()
        self.acpi = self.port / "firmware_node/path"
        self.acpi.parent.mkdir(parents=True)
        self.acpi.write_text(r"\_SB_.PCI0.GPP7.UP00.DP40.UP00.DP10" + "\n")
        (self.port / "vendor").write_text("0x1022\n")
        (self.port / "device").write_text("0x43f5\n")
        self.control = self.bus / "rescan"
        self.control.touch()

    def plug(self, device="0x1107"):
        self.slot.mkdir()
        (self.slot / "vendor").write_text("0x17cb\n")
        (self.slot / "device").write_text(device + "\n")

    def unplug(self):
        for entry in self.slot.iterdir():
            entry.unlink()
        self.slot.rmdir()

    def tick(self):
        return subprocess.run(
            ["bash", SCRIPT, self.bus],
            env={**os.environ, "RUNTIME_DIRECTORY": str(self.state)},
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            check=True,
        ).stdout

    def expect_scan(self, expected):
        self.control.write_text("")
        message = self.tick()
        self.assertEqual(self.control.read_text(), "1\n" if expected else "")
        return message

    def test_loss_after_boot_is_bounded_and_rearms(self):
        self.plug()
        self.assertEqual(self.expect_scan(False), "")
        self.unplug()
        self.expect_scan(False)
        self.expect_scan(True)
        self.assertIn("still absent", self.expect_scan(True))
        self.assertEqual(self.expect_scan(False), "")
        self.plug()
        self.assertIn("rearmed", self.expect_scan(False))
        self.unplug()
        self.expect_scan(False)
        self.expect_scan(True)

    def test_short_disappearance_never_scans(self):
        self.expect_scan(False)
        self.plug()
        self.expect_scan(False)
        self.assertEqual(self.expect_scan(False), "")

    def test_guard_changes_between_attempts_do_not_spend_or_reset_budget(self):
        self.expect_scan(False)
        self.expect_scan(True)
        for attr, new_reason in (
            (self.acpi, True), (self.port / "vendor", True), (self.port / "device", False)
        ):
            with self.subTest(attr=attr):
                original = attr.read_text()
                attr.unlink()
                self.assertEqual("Skipping" in self.expect_scan(False), new_reason)
                attr.write_text("wrong\n")
                self.assertEqual(self.expect_scan(False), "")
                attr.write_text(original)
        self.plug(device="0xffff")
        self.assertIn("occupies", self.expect_scan(False))
        self.unplug()
        sibling = self.port / "0000:0e:01.0"
        sibling.mkdir()
        self.expect_scan(False)
        sibling.rmdir()
        self.assertIn("attempt 2/2", self.expect_scan(True))
        self.expect_scan(False)

    def test_missing_control_does_not_create_it(self):
        self.control.unlink()
        self.assertIn("unavailable", self.tick())
        self.assertFalse(self.control.exists())
        self.assertEqual(self.tick(), "")
        self.control.touch()
        self.expect_scan(False)
        self.expect_scan(True)

    def test_rejected_writes_are_bounded(self):
        self.control.unlink()
        self.control.mkdir()  # The redirection fails without modifying any kernel state.
        self.tick()
        self.assertIn("Kernel rejected", self.tick())
        self.assertIn("Kernel rejected", self.tick())
        self.assertEqual(self.tick(), "")


if __name__ == "__main__":
    SCRIPT = sys.argv.pop(1)
    unittest.main()
