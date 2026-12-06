"""Balance runner process isolation and failure reporting."""

import json
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import run_adventure_balance as balance


class BalanceRunnerTests(unittest.TestCase):
    job = (42, "quiet_descent", "volcha", "normal", 3, None)

    def test_isolated_runs_and_defeat(self):
        summary = {"type": "summary", "outcome": "defeat", "completed": 2}
        with patch.object(balance.subprocess, "run", return_value=subprocess.CompletedProcess(
                [], 0, "BALANCE " + json.dumps(summary), "")) as execute:
            self.assertEqual(balance.simulate("godot", self.job, 10), [summary])
            first = execute.call_args.kwargs["env"]["XDG_DATA_HOME"]
            balance.simulate("godot", self.job, 10)
            second = execute.call_args.kwargs["env"]["XDG_DATA_HOME"]
            self.assertNotEqual(first, second)
            self.assertFalse(Path(first).exists())
            self.assertFalse(Path(second).exists())

    def test_timeout_keeps_completed_rows(self):
        row = {"type": "raid", "raid": 1}
        output = ("BALANCE " + json.dumps(row) + "\n").encode()
        with patch.object(balance.subprocess, "run", side_effect=subprocess.TimeoutExpired([], 1, output=output)):
            rows = balance.simulate("godot", self.job, 1)
        self.assertEqual(rows[0], row)
        self.assertEqual(rows[-1]["type"], "runner_error")
        self.assertIn("timeout", rows[-1]["error"])

    def test_script_error_not_a_game_defeat(self):
        with patch.object(balance.subprocess, "run", return_value=subprocess.CompletedProcess(
                [], 0, "BALANCE {\"type\":\"summary\",\"outcome\":\"defeat\"}", "SCRIPT ERROR: bad state")):
            self.assertEqual(balance.simulate("godot", self.job, 1)[-1]["type"], "runner_error")

    def test_probe_runs_exactly_one_raid(self):
        with patch.object(balance.subprocess, "run", return_value=subprocess.CompletedProcess([], 0, "", "")) as execute:
            balance.simulate("godot", (*self.job[:-1], 61), 1)
        self.assertEqual(execute.call_args.args[0][-2:], ["1", "61"])


if __name__ == "__main__":
    unittest.main()
