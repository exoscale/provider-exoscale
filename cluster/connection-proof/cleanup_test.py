import json
import unittest
from unittest.mock import patch

from cleanup import cleanup


class CleanupTest(unittest.TestCase):
    name = "pr52-proof-12345"
    service = {"name": name, "type": "pg", "plan": "hobbyist-2"}

    @patch("cleanup.subprocess.run")
    @patch("cleanup.subprocess.check_output", return_value="[]")
    def test_absent_service_is_not_deleted(self, output, run):
        cleanup(["exo"], self.name)
        run.assert_not_called()

    @patch("cleanup.subprocess.run")
    @patch("cleanup.subprocess.check_output")
    def test_only_the_named_service_is_deleted(self, output, run):
        output.side_effect = [json.dumps([self.service, {"name": "unrelated"}]), "[]"]
        cleanup(["exo"], self.name)
        run.assert_called_once_with([
            "exo", "dbaas", "delete", self.name, "--zone", "ch-gva-2", "--force",
        ], check=True)

    @patch("cleanup.subprocess.run")
    @patch("cleanup.subprocess.check_output")
    def test_unexpected_service_is_not_deleted(self, output, run):
        output.return_value = json.dumps([{**self.service, "plan": "startup-4"}])
        with self.assertRaises(ValueError):
            cleanup(["exo"], self.name)
        run.assert_not_called()

    @patch("cleanup.time.sleep")
    @patch("cleanup.subprocess.run")
    @patch("cleanup.subprocess.check_output")
    def test_deletion_must_be_confirmed(self, output, run, sleep):
        output.return_value = json.dumps([self.service])
        with self.assertRaises(TimeoutError):
            cleanup(["exo"], self.name)

    @patch("cleanup.subprocess.check_output")
    def test_names_outside_the_proof_are_rejected(self, output):
        with self.assertRaises(ValueError):
            cleanup(["exo"], "production")
        output.assert_not_called()


if __name__ == "__main__":
    unittest.main()
