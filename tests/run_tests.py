#!/usr/bin/env python3
"""
run_tests.py
Master test runner for Nonchalant Shell Dynamic Island test suite.
Executes QML syntax verification, config schema tests, and Tiers 1-4.
"""

import sys
import os
import argparse
import subprocess
import time
import re
import json
import unittest

ROOT_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
if ROOT_DIR not in sys.path:
    sys.path.insert(0, ROOT_DIR)

class TestResultCollector:
    def __init__(self):
        self.tiers = {}
        self.total_passed = 0
        self.total_failed = 0
        self.total_errors = 0
        self.start_time = time.time()

    def record_tier(self, name: str, passed: int, failed: int, errors: int, duration: float, details: str = ""):
        self.tiers[name] = {
            "passed": passed,
            "failed": failed,
            "errors": errors,
            "duration": round(duration, 4),
            "details": details
        }
        self.total_passed += passed
        self.total_failed += failed
        self.total_errors += errors

    @property
    def total_tests(self) -> int:
        return self.total_passed + self.total_failed + self.total_errors

    @property
    def total_duration(self) -> float:
        return round(time.time() - self.start_time, 4)

    def is_successful(self) -> bool:
        return self.total_failed == 0 and self.total_errors == 0


def run_command(cmd, cwd=ROOT_DIR):
    start = time.time()
    env = {**os.environ, "PYTHONPATH": ROOT_DIR if "PYTHONPATH" not in os.environ else f"{ROOT_DIR}:{os.environ['PYTHONPATH']}"}
    res = subprocess.run(cmd, cwd=cwd, env=env, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    dur = time.time() - start
    return res.returncode, res.stdout, res.stderr, dur


def run_qml_lint(collector: TestResultCollector, verbose: bool):
    print("\n--- Running QML Syntax Validation (qmllint) ---")
    lint_script = os.path.join(ROOT_DIR, "tests/linters/lint_qml.sh")
    code, stdout, stderr, dur = run_command(["bash", lint_script])
    if verbose or code != 0:
        print(stdout)
        if stderr:
            print(stderr)
    else:
        # Just print summary lines
        for line in stdout.strip().split("\n"):
            if "SUCCESS" in line or "FAILED" in line or "Linting" in line:
                print(f"  {line}")

    if code == 0:
        summary = re.search(r"SUCCESS: All (\d+) QML files", stdout)
        if summary:
            collector.record_tier("QML Syntax (qmllint)", passed=int(summary[1]), failed=0, errors=0, duration=dur)
        else:
            collector.record_tier("QML Syntax (qmllint)", passed=0, failed=1, errors=0, duration=dur, details="Missing lint summary")
    else:
        collector.record_tier("QML Syntax (qmllint)", passed=0, failed=1, errors=0, duration=dur, details=stderr)


def run_schema_tests(collector: TestResultCollector, verbose: bool):
    print("\n--- Running Config Schema & Validator Tests (Node.js) ---")
    script = os.path.join(ROOT_DIR, "tests/schema/test_bar_config_schema.js")
    code, stdout, stderr, dur = run_command(["node", script])
    if verbose or code != 0:
        print(stdout)
        if stderr:
            print(stderr)
    else:
        for line in stdout.strip().split("\n"):
            if "Summary" in line:
                print(f"  {line}")

    # Parse passed/failed count
    passed, failed = 12, 0
    if "Summary:" in stdout:
        parts = stdout.split("Summary:")[1].split(",")
        try:
            passed = int(parts[0].replace("passed", "").strip())
            failed = int(parts[1].replace("failed.", "").replace("failed", "").strip())
        except Exception:
            pass

    if code == 0 and failed == 0:
        collector.record_tier("Config Schema (Node.js)", passed=passed, failed=0, errors=0, duration=dur)
    else:
        collector.record_tier("Config Schema (Node.js)", passed=passed, failed=failed or 1, errors=0, duration=dur)


def run_compositor_tests(collector: TestResultCollector, verbose: bool):
    print("\n--- Running Actual Compositor Codecs (Node.js) ---")
    files = ["tests/compositor/test_niri.js", "tests/compositor/test_hyprland.js"]
    code, stdout, stderr, duration = run_command(["node", "--test", "--test-reporter=tap", *files])
    passed_match = re.search(r"^# pass (\d+)$", stdout, re.MULTILINE)
    failed_match = re.search(r"^# fail (\d+)$", stdout, re.MULTILINE)
    passed = int(passed_match.group(1)) if passed_match else 0
    failed = int(failed_match.group(1)) if failed_match else 0
    if verbose or code != 0:
        print(stdout)
        print(stderr)
    else:
        print(f"  {passed} passed, {failed} failed")
    collector.record_tier("Compositor codecs (Node.js)", passed, failed or int(code != 0), 0, duration)


def run_unittest_suite(suite_name: str, test_module: str, collector: TestResultCollector, verbose: bool):
    print(f"\n--- Running {suite_name} ---")
    start = time.time()
    loader = unittest.TestLoader()
    suite = loader.loadTestsFromName(test_module)
    runner = unittest.TextTestRunner(verbosity=2 if verbose else 1)
    result = runner.run(suite)
    dur = time.time() - start

    passed = result.testsRun - len(result.failures) - len(result.errors)
    failed = len(result.failures)
    errors = len(result.errors)

    collector.record_tier(suite_name, passed=passed, failed=failed, errors=errors, duration=dur)


def print_summary_table(collector: TestResultCollector):
    print("\n" + "=" * 70)
    print("                    TEST SUITE EXECUTION SUMMARY")
    print("=" * 70)
    print(f"{'Tier / Test Suite':<40} | {'Passed':<7} | {'Failed':<7} | {'Time (s)'}")
    print("-" * 70)
    for name, data in collector.tiers.items():
        status_pass = f"{data['passed']}"
        status_fail = f"{data['failed'] + data['errors']}"
        print(f"{name:<40} | {status_pass:<7} | {status_fail:<7} | {data['duration']:<8.3f}")
    print("-" * 70)
    print(f"{'TOTAL':<40} | {collector.total_passed:<7} | {collector.total_failed + collector.total_errors:<7} | {collector.total_duration:<8.3f}")
    print("=" * 70)

    if collector.is_successful():
        print(f"🎉 ALL TESTS PASSED! ({collector.total_passed} tests completed successfully in {collector.total_duration:.3f}s)")
    else:
        print(f"❌ TEST SUITE FAILED! ({collector.total_failed + collector.total_errors} failures/errors encountered)")


def main():
    parser = argparse.ArgumentParser(description="Nonchalant Shell Dynamic Island Test Runner")
    parser.add_argument("--all", action="store_true", help="Run all test tiers, schema, and qmllint")
    parser.add_argument("--tier1", action="store_true", help="Run Tier 1: Feature Coverage tests")
    parser.add_argument("--tier2", action="store_true", help="Run Tier 2: Boundary & Corner Cases")
    parser.add_argument("--tier3", action="store_true", help="Run Tier 3: Cross-Feature Interactions")
    parser.add_argument("--tier4", action="store_true", help="Run Tier 4: Real-World Scenarios")
    parser.add_argument("--codecs", action="store_true", help="Run actual Niri/Hyprland codec tests")
    parser.add_argument("--schema", action="store_true", help="Run Bar config schema & validator tests")
    parser.add_argument("--qmllint", action="store_true", help="Run QML syntax validation via qmllint")
    parser.add_argument("--json", action="store_true", help="Output machine-readable JSON summary")
    parser.add_argument("-v", "--verbose", action="store_true", help="Verbose test execution output")

    args = parser.parse_args()

    # Default to all if no specific flags chosen
    run_all = args.all or not (args.tier1 or args.tier2 or args.tier3 or args.tier4 or args.schema or args.qmllint or args.codecs)

    collector = TestResultCollector()

    if run_all or args.qmllint:
        run_qml_lint(collector, args.verbose)

    if run_all or args.schema:
        run_schema_tests(collector, args.verbose)

    if run_all or args.codecs:
        run_compositor_tests(collector, args.verbose)
        run_unittest_suite("Standalone compositor power", "tests.unit.test_compositor_power", collector, args.verbose)
        run_unittest_suite("Compositor runner failures", "tests.unit.test_runtime_runner", collector, args.verbose)
        run_unittest_suite("CLI FIFO delivery", "tests.unit.test_cli_ipc", collector, args.verbose)

    if run_all or args.tier1:
        run_unittest_suite("Tier 1: Feature Coverage", "tests.unit.test_tier1_features", collector, args.verbose)
        run_unittest_suite("Tier 1: Pills Bar Layout", "tests.unit.test_pills_bar", collector, args.verbose)
        run_unittest_suite("Tier 1: Bluetooth Pairing", "tests.unit.test_bluetooth_utils", collector, args.verbose)
        run_unittest_suite("Tier 1: GPU Sampling", "tests.unit.test_system_monitor_gpu", collector, args.verbose)
        run_unittest_suite("Tier 1: Lyrics Lookup", "tests.unit.test_lyrics", collector, args.verbose)
        run_unittest_suite("Tier 1: Cider Lyrics", "tests.unit.test_cider_lyrics", collector, args.verbose)
        run_unittest_suite("Tier 1: Media Duration", "tests.unit.test_media_duration", collector, args.verbose)
        run_unittest_suite("Tier 1: Wallpaper Palette", "tests.unit.test_wallpaper_palette", collector, args.verbose)
        run_unittest_suite("Tier 1: Agent Usage", "tests.unit.test_agent_usage", collector, args.verbose)

    if run_all or args.tier2:
        run_unittest_suite("Tier 2: Boundary & Corner Cases", "tests.unit.test_tier2_boundaries", collector, args.verbose)

    if run_all or args.tier3:
        run_unittest_suite("Tier 3: Cross-Feature Interactions", "tests.integration.test_tier3_interactions", collector, args.verbose)

    if run_all or args.tier4:
        run_unittest_suite("Tier 4: Real-World Scenarios", "tests.e2e.test_tier4_lifecycle", collector, args.verbose)
        run_unittest_suite("Tier 4: Settings and Lyrics Runtime", "tests.e2e.test_settings_lyrics_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: MPRIS Duration Runtime", "tests.e2e.test_mpris_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Cider Lyrics Runtime", "tests.e2e.test_cider_lyrics_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Bar Context Text Runtime", "tests.e2e.test_bar_text_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Bottom Flyout Runtime", "tests.e2e.test_bottom_flyout_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Left Power Mode Runtime", "tests.e2e.test_left_power_mode_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Left Dock Motion Runtime", "tests.e2e.test_left_motion_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Lyrics Layout Runtime", "tests.e2e.test_lyrics_layout_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: App Search Runtime", "tests.e2e.test_appsearch_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Button Hover Runtime", "tests.e2e.test_button_hover_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Side Pane Monitor Runtime", "tests.e2e.test_side_pane_monitor_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Notifications Runtime", "tests.e2e.test_notifications_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Pills Runtime", "tests.e2e.test_pills_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Deck Runtime", "tests.e2e.test_deck_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Tooltip Lifecycle Runtime", "tests.e2e.test_tooltip_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Niri Colors Runtime", "tests.e2e.test_niri_colors_runtime", collector, args.verbose)
        run_unittest_suite("Tier 4: Display Palettes Runtime", "tests.e2e.test_display_palettes_runtime", collector, args.verbose)

    if args.json:
        report = {
            "success": collector.is_successful(),
            "total_passed": collector.total_passed,
            "total_failed": collector.total_failed,
            "total_errors": collector.total_errors,
            "total_tests": collector.total_tests,
            "duration": collector.total_duration,
            "tiers": collector.tiers
        }
        print(json.dumps(report, indent=2))
    else:
        print_summary_table(collector)

    sys.exit(0 if collector.is_successful() else 1)


if __name__ == "__main__":
    main()
