"""Tests for the test runner without requiring Godot."""

from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import run_tests


class RunnerTests(unittest.TestCase):
    def test_discovery_sorted_and_filtered(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tests").mkdir()
            for name in ("test_z.gd", "test_a.gd", "helper.gd"):
                (root / "tests" / name).touch()
            self.assertEqual([p.name for p in run_tests.discover(root, "")],
                             ["test_a.gd", "test_z.gd"])
            self.assertEqual([p.name for p in run_tests.discover(root, "_Z")], ["test_z.gd"])

    def test_failure_is_detected_even_with_zero_exit_code(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "tests" / "test_a.gd"
            path.parent.mkdir()
            path.touch()
            with patch("run_tests.subprocess.run") as execute:
                execute.return_value.returncode = 0
                execute.return_value.stdout = "SCRIPT ERROR: Assertion failed.\n"
                execute.return_value.stderr = ""
                self.assertEqual(run_tests.run_test("godot", root, path, 1)[0], "FAIL")

    def test_group_manifest_matches_existing_tests(self):
        root = Path(__file__).resolve().parents[2]
        configured = run_tests.group_regression_tests(root)
        discovered = {item.name for item in run_tests.discover(root, "")}
        self.assertTrue(configured)
        self.assertTrue(configured <= discovered, sorted(configured - discovered))

    def test_durability_manifest_matches_existing_tests(self):
        root = Path(__file__).resolve().parents[2]
        configured = run_tests.regression_tests(root, "durability")
        discovered = {item.name for item in run_tests.discover(root, "")}
        self.assertTrue({"test_durability_energy_adventure.gd",
                         "test_durability_energy_playback.gd"} <= configured)
        self.assertTrue(configured <= discovered, sorted(configured - discovered))

    def test_generation_manifest_includes_all_generation_tests(self):
        root = Path(__file__).resolve().parents[2]
        configured = run_tests.regression_tests(root, "generation")
        discovered = {item.name for item in run_tests.discover(root, "dungeon_generation_")}
        self.assertTrue(discovered <= configured, sorted(discovered - configured))
        self.assertTrue(configured <= {item.name for item in run_tests.discover(root, "")})

    def test_saves_manifest_includes_all_save_and_expedition_tests(self):
        root = Path(__file__).resolve().parents[2]
        configured = run_tests.regression_tests(root, "saves")
        discovered = {item.name for item in run_tests.discover(root, "")}
        required = {name for name in discovered if name.startswith((
            "test_stage5_", "test_progress_", "test_expedition_", "test_playthrough_"))}
        self.assertTrue(required <= configured, sorted(required - configured))
        self.assertTrue(configured <= discovered, sorted(configured - discovered))

    def test_campaign_editor_suite_includes_legacy_and_shared_tests(self):
        root = Path(__file__).resolve().parents[2]
        configured = run_tests.regression_tests(root, "campaign_editor")
        discovered = {item.name for item in run_tests.discover(root, "")}
        self.assertTrue({name for name in discovered if not name.startswith("test_adventure_")} <= configured)
        self.assertTrue({"test_campaign_editor_adventure_isolation.gd", "test_adventure_launch.gd",
                         "test_adventure_shop_transactions.gd", "test_adventure_multiple_cycles.gd"} <= configured)
        self.assertNotIn("test_adventure_generation_matrix_inferno.gd", configured)

    def test_parallel_runs_report_every_result(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "tests").mkdir()
            (root / "project.godot").touch()
            for name in ("test_a.gd", "test_b.gd"):
                (root / "tests" / name).touch()
            with patch("run_tests.shutil.which", return_value="godot"), \
                    patch("run_tests.run_test", side_effect=[("PASS", 0.1, ""), ("FAIL", 0.1, "assertion")]) as execute:
                self.assertEqual(run_tests.main(["--project", str(root), "--workers", "2"]), 1)
                self.assertEqual(execute.call_count, 2)

    def test_user_data_is_isolated(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "test_a.gd"
            with patch("run_tests.subprocess.run") as execute:
                execute.return_value.returncode = 0
                execute.return_value.stdout = ""
                execute.return_value.stderr = ""
                run_tests.run_test("godot", root, path, 1)
                first = execute.call_args.kwargs["env"]["XDG_DATA_HOME"]
                run_tests.run_test("godot", root, path, 1)
                second = execute.call_args.kwargs["env"]["XDG_DATA_HOME"]
                self.assertNotEqual(first, second)
                self.assertFalse(Path(first).exists())
                self.assertFalse(Path(second).exists())

    def test_timeout_is_reported(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            path = root / "tests" / "test_a.gd"
            path.parent.mkdir()
            path.touch()
            with patch("run_tests.subprocess.run", side_effect=run_tests.subprocess.TimeoutExpired("godot", 1)):
                self.assertEqual(run_tests.run_test("godot", root, path, 1)[0], "TIMEOUT")


if __name__ == "__main__":
    unittest.main()
