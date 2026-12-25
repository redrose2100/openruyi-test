#!/usr/bin/env python3
# Copyright (c) 2026. openRuyi contributors. ALL rights reserved.
# This program is licensed under Mulan PSL v2.
#
# @Desc: turn an upstream run into the one machine-readable line the platform
#        greps for, plus a small human block. The full upstream console and the
#        per-test logs stay in the temporary directory; only failed tests and
#        the first three lines of their output reach the case log.
#
# Verdict rules (baseline comparison, never "all green"):
#   * a failure listed in manifest/baseline.tsv for this tool/group/kernel is
#     known and does not turn the case red;
#   * any other failure is new and turns the case red;
#   * a broken (TBROK) test always turns the case red;
#   * a report that is missing, empty, malformed, or does not cover every test
#     of the group is UNKNOWN, which is also red. Never PASS without evidence.
#
# kselftest groups are TAP streams (tools/testing/selftests/kselftest.h): a plan
# line "1..N" followed by "ok N name" / "not ok N name" and TAP directives
# (# SKIP, # XFAIL, # XPASS, # TODO, # error). The plan is the coverage contract:
# a run whose result count does not reach the plan was killed or truncated and
# is UNKNOWN, never PASS.

import argparse
import fnmatch
import json
import os
import re
import sys


class ReportError(Exception):
    """The upstream result cannot be turned into a trustworthy verdict."""


def parse_baseline(path):
    entries = []
    try:
        handle = open(path, "r", encoding="utf-8")
    except OSError as err:
        raise ReportError("cannot read baseline %s: %s" % (path, err))
    with handle:
        for lineno, raw in enumerate(handle, 1):
            line = raw.rstrip("\r\n")
            if not line.strip() or line.lstrip().startswith("#"):
                continue
            fields = line.split("\t")
            if len(fields) != 5:
                raise ReportError(
                    "baseline line %d has %d fields, expected 5 "
                    "(tool, group, test, kernel_regex, reason)" % (lineno, len(fields))
                )
            tool, group, test, kernel_regex, reason = [f.strip() for f in fields]
            if not reason:
                raise ReportError("baseline line %d has an empty reason" % lineno)
            if not kernel_regex:
                raise ReportError("baseline line %d has an empty kernel_regex" % lineno)
            try:
                re.compile(kernel_regex)
            except re.error as err:
                raise ReportError(
                    "baseline line %d has an invalid kernel_regex: %s" % (lineno, err)
                )
            entries.append((tool, group, test, kernel_regex, reason))
    return entries


def _baseline_field_match(value, pattern):
    # Literal rows must win over glob interpretation: kselftest TAP names carry
    # characters like "[dontunnmap]" that fnmatch would read as a character
    # class, silently never matching the very failure they describe.
    if value == pattern:
        return True
    return fnmatch.fnmatchcase(value, pattern)


def baseline_hit(entries, tool, group, test, kernel):
    for b_tool, b_group, b_test, b_kernel, b_reason in entries:
        if b_tool not in ("*", tool):
            continue
        if not _baseline_field_match(group, b_group):
            continue
        if not _baseline_field_match(test, b_test):
            continue
        if not re.search(b_kernel, kernel):
            continue
        return b_reason
    return None


def first_lines(text, count):
    lines = str(text or "").splitlines()
    return [line for line in lines[:count]]


def bad_lines(text, limit):
    found = []
    for line in str(text or "").splitlines():
        if "TFAIL" in line or "TBROK" in line or "TSUMM" in line:
            found.append(line)
            if len(found) >= limit:
                break
    return found


class Failure:
    def __init__(self, name, status, failed=0, broken=0, log="", note=""):
        self.name = name
        self.status = status
        self.failed = failed
        self.broken = broken
        self.log = log
        self.note = note



TAP_PLAN_RE = re.compile(r"^1\.\.(\d+)\s*$")
TAP_RESULT_RE = re.compile(r"^(not ok|ok)\s+(\d+)(?:\s+(.*))?$")
TAP_DIRECTIVE_RE = re.compile(r"#\s*(SKIP|XFAIL|XPASS|TODO|error)\b\s*(.*)$", re.IGNORECASE)


def parse_kselftest(path, expected):
    """Turn a kselftest TAP console into counts plus per-test failures."""
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as handle:
            lines = handle.read().splitlines()
    except OSError as err:
        raise ReportError("cannot read kselftest console %s: %s" % (path, err))

    for line in lines:
        if line.startswith("Bail out!"):
            raise ReportError("kselftest bailed out: %s" % line[:120])

    plan = None
    passed = failed = skipped = broken = xfail = 0
    seen = 0
    failures = []
    for line in lines:
        match = TAP_PLAN_RE.match(line)
        if match:
            plan = int(match.group(1))
            continue
        match = TAP_RESULT_RE.match(line)
        if not match:
            continue
        code, number, rest = match.group(1), match.group(2), (match.group(3) or "").strip()
        seen += 1
        directive = TAP_DIRECTIVE_RE.search(rest)
        name = rest[: directive.start()].strip() if directive else rest
        kind = directive.group(1).upper() if directive else ""
        label = name or ("test_%s" % number)
        if code == "ok" and kind in ("SKIP", "XFAIL"):
            skipped += 1
            if kind == "XFAIL":
                xfail += 1
            continue
        if code == "ok":
            # plain ok, and ok # XPASS / # TODO (an expected failure that
            # passed): upstream counts these as passing and so do we.
            passed += 1
            continue
        if kind in ("TODO", "SKIP"):
            skipped += 1
            continue
        failed += 1
        if kind == "ERROR":
            broken += 1
        failures.append(
            Failure(
                label,
                "fail",
                1,
                1 if kind == "ERROR" else 0,
                "",
                "tap=%s directive=%s" % (line.strip()[:120], kind or "none"),
            )
        )

    if plan is None:
        raise ReportError("kselftest console has no TAP plan line (1..N)")
    if seen == 0:
        raise ReportError("kselftest console has no TAP result lines")
    if plan != seen:
        raise ReportError(
            "kselftest plan/result mismatch: planned %d, reported %d (killed or truncated run)"
            % (plan, seen)
        )
    if expected and plan != expected:
        raise ReportError(
            "kselftest plan %d does not match the group manifest count %d" % (plan, expected)
        )

    return {
        "passed": passed,
        "failed": failed,
        "skipped": skipped,
        "broken": broken,
        "xfail": xfail,
        "total": plan,
        "duration": 0,
        "failures": failures,
    }


def parse_ltp(path, expected):
    try:
        with open(path, "r", encoding="utf-8") as handle:
            data = json.load(handle)
    except (OSError, ValueError) as err:
        raise ReportError("cannot read LTP JSON report: %s" % err)

    if not isinstance(data, dict):
        raise ReportError("LTP JSON report is not an object")
    results = data.get("results")
    stats = data.get("stats")
    if not isinstance(results, list) or not results:
        raise ReportError("LTP JSON report has no test results")
    if not isinstance(stats, dict):
        raise ReportError("LTP JSON report has no stats block")

    try:
        passed = int(stats["passed"])
        failed = int(stats["failed"])
        skipped = int(stats["skipped"])
        broken = int(stats["broken"])
        duration = int(float(stats.get("runtime", 0)))
    except (KeyError, TypeError, ValueError) as err:
        raise ReportError("LTP stats block is malformed: %s" % err)

    failures = []
    for item in results:
        if not isinstance(item, dict):
            raise ReportError("LTP result entry is not an object")
        name = item.get("test_fqn") or "<unknown>"
        status = str(item.get("status", ""))
        test = item.get("test") or {}
        t_failed = int(test.get("failed", 0) or 0)
        t_broken = int(test.get("broken", 0) or 0)
        if t_failed or t_broken or status in ("fail", "brok"):
            failures.append(
                Failure(name, status, t_failed, t_broken, test.get("log", ""))
            )

    # A failure count without a matching per-test entry means the report and the
    # summary disagree; never let that read as green.
    if failed > sum(f.failed for f in failures):
        failures.append(
            Failure(
                "<stats-only>",
                "fail",
                failed - sum(f.failed for f in failures),
                0,
                "",
                "stats report failures that no result entry carries",
            )
        )

    if expected is not None and len(results) != expected:
        raise ReportError(
            "incomplete run: %d of %d tests produced a result" % (len(results), expected)
        )

    total = passed + failed + skipped + broken
    if total <= 0:
        raise ReportError("LTP report counts sum to zero")

    return {
        "passed": passed,
        "failed": failed,
        "skipped": skipped,
        "broken": broken,
        "total": total,
        "duration": duration,
        "failures": failures,
    }


def read_result_file(path):
    values = {}
    with open(path, "r", encoding="utf-8", errors="replace") as handle:
        for line in handle:
            key, sep, value = line.rstrip("\r\n").partition("\t")
            if sep:
                values[key] = value
    return values


def parse_blktests(results_dir, group, expected_dir):
    if not os.path.isdir(results_dir):
        raise ReportError("blktests output directory is missing: %s" % results_dir)

    # blktests writes one result per (test, device): a device test of a group
    # appears under results/<dev>/<group>/<NNN>, a device-less test under
    # results/nodev/<group>/<NNN>. So the total is not the number of test files.
    # A killed run is detected by the last test of the group having no result:
    # check executes the group in sorted order and writes the result last.
    expected_last = None
    if expected_dir:
        if not os.path.isdir(expected_dir):
            raise ReportError("blktests test directory is missing: %s" % expected_dir)
        names = [n for n in os.listdir(expected_dir) if re.fullmatch(r"\d+", n)]
        if not names:
            raise ReportError("blktests test directory is empty: %s" % expected_dir)
        expected_last = max(names, key=int)

    entries = []
    pattern = re.compile(r"\d+$")
    for root, _dirs, files in os.walk(results_dir):
        if os.path.basename(root) != group:
            continue
        for name in files:
            if not pattern.fullmatch(name):
                continue
            path = os.path.join(root, name)
            try:
                values = read_result_file(path)
            except OSError as err:
                raise ReportError("cannot read blktests result %s: %s" % (path, err))
            entries.append((root, name, path, values))

    if not entries:
        raise ReportError("no blktests result files under %s" % results_dir)
    if expected_last is not None:
        # Every result directory that should have run the last test must carry
        # its result. A test_device test runs once per TEST_DEV; a test() test
        # runs in nodev. A killed run leaves the last of those missing.
        roots = {root for root, _name, _path, _values in entries}
        last_source = os.path.join(expected_dir, expected_last)
        needs_device = False
        try:
            with open(last_source, "r", encoding="utf-8", errors="replace") as handle:
                needs_device = bool(
                    re.search(
                        r"^\s*(?:test_device|test_device_array)\s*\(\)",
                        handle.read(),
                        re.MULTILINE,
                    )
                )
        except OSError as err:
            raise ReportError("cannot read blktests test %s: %s" % (last_source, err))
        wanted_roots = {
            root
            for root in roots
            if (os.path.basename(os.path.dirname(root)) != "nodev") == needs_device
        }
        if not wanted_roots:
            raise ReportError(
                "incomplete run: no result directory for the last test %s/%s"
                % (group, expected_last)
            )
        for root in sorted(wanted_roots):
            if not any(
                root == entry_root and name == expected_last
                for entry_root, name, _path, _values in entries
            ):
                raise ReportError(
                    "incomplete run: last test %s/%s produced no result in %s"
                    % (group, expected_last, root)
                )

    passed = failed = skipped = 0
    duration = 0.0
    failures = []
    for _root, name, path, values in entries:
        status = values.get("status", "")
        try:
            duration += float(str(values.get("runtime", "0")).rstrip("s"))
        except ValueError:
            pass
        if status == "pass":
            passed += 1
        elif status == "fail":
            failed += 1
            failures.append(
                Failure(
                    "%s/%s" % (group, name),
                    "fail",
                    1,
                    0,
                    "",
                    "reason=%s exit_status=%s"
                    % (values.get("reason", "?"), values.get("exit_status", "?")),
                )
            )
            bad = path + ".out.bad"
            if os.path.isfile(bad):
                with open(bad, "r", encoding="utf-8", errors="replace") as handle:
                    failures[-1].log = "".join(handle.readlines()[:3])
        elif status == "not run":
            skipped += 1
        else:
            failed += 1
            failures.append(
                Failure(
                    "%s/%s" % (group, name),
                    "fail",
                    1,
                    0,
                    "",
                    "result file has no usable status: %r" % status,
                )
            )

    return {
        "passed": passed,
        "failed": failed,
        "skipped": skipped,
        "broken": 0,
        "total": passed + failed + skipped,
        "duration": int(duration),
        "failures": failures,
    }


def format_human(args, result, known, new, kernel, version):
    lines = ["===== UPSTREAM RESULT ====="]
    lines.append("tool      %s" % args.tool)
    lines.append("group     %s" % args.group)
    lines.append("baseline  %s (kernel %s)" % (args.baseline, kernel))
    if version:
        lines.append("version   %s" % version)
    lines.append(
        "total %d   pass %d   fail %d   skip %d   brok %d"
        % (
            result["total"],
            result["passed"],
            result["failed"],
            result["skipped"],
            result["broken"],
        )
    )
    if result.get("xfail"):
        # TAP XFAIL results are counted as skips (nothing executed and nothing
        # broken); the separate line keeps that visible in the human block.
        lines.append("expected-fail %d (counted in skip)" % result["xfail"])
    lines.append("known-fail %s" % (",".join(known) if known else "none"))
    lines.append("new-fail  %s" % (",".join(new) if new else "none"))
    if getattr(args, "all_skipped", False):
        lines.append("note      every test skipped; nothing executed")
    lines.append("verdict   %s" % args.verdict)
    lines.append("====================")
    return lines


def main(argv=None):
    parser = argparse.ArgumentParser(description="summarize an upstream test run")
    parser.add_argument("--tool", required=True, choices=("ltp", "blktests", "kselftest"))
    parser.add_argument("--group", required=True)
    parser.add_argument("--baseline", required=True)
    parser.add_argument("--kernel", default="")
    parser.add_argument("--version", default="")
    parser.add_argument("--report", help="kirk JSON report (ltp)")
    parser.add_argument("--results", help="blktests output directory (blktests)")
    parser.add_argument("--expected", type=int, help="expected LTP test count")
    parser.add_argument("--expected-dir", help="blktests tests/<group> directory")
    parser.add_argument("--duration", type=int, default=0, help="wall clock seconds measured by the case")
    parser.add_argument("--console", help="upstream console log, first 3 lines only")
    parser.add_argument("--evidence-lines", type=int, default=40)
    args = parser.parse_args(argv)

    args.verdict = "UNKNOWN"
    try:
        entries = parse_baseline(args.baseline)
        if args.tool == "ltp":
            if not args.report:
                raise ReportError("--report is required for tool=ltp")
            result = parse_ltp(args.report, args.expected)
        elif args.tool == "kselftest":
            if not args.console:
                raise ReportError("--console is required for tool=kselftest")
            result = parse_kselftest(args.console, args.expected)
            result["duration"] = args.duration
        else:
            if not args.results:
                raise ReportError("--results is required for tool=blktests")
            result = parse_blktests(args.results, args.group, args.expected_dir)

        known = []
        new = []
        reasons = {}
        for failure in result["failures"]:
            reason = baseline_hit(
                entries, args.tool, args.group, failure.name, args.kernel
            )
            if reason is None:
                if failure.name not in new:
                    new.append(failure.name)
            else:
                if failure.name not in known:
                    known.append(failure.name)
                reasons[failure.name] = reason

        if new or result["broken"]:
            args.verdict = "FAIL"
        else:
            args.verdict = "PASS"

        # A group where nothing executed is not evidence of health. It is the
        # classic false green for a missing kernel feature: every test self-skips.
        all_skipped = (
            result["passed"] == 0
            and result["failed"] == 0
            and result["skipped"] > 0
        )
        if all_skipped:
            args.verdict = "UNKNOWN"
            args.all_skipped = True

        print(
            "UPSTREAM_RESULT passed=%d failed=%d skipped=%d tool=%s group=%s "
            "total=%d broken=%d new_fail=%d verdict=%s duration=%ds%s"
            % (
                result["passed"],
                result["failed"],
                result["skipped"],
                args.tool,
                args.group,
                result["total"],
                result["broken"],
                len(new),
                args.verdict,
                result["duration"],
                " reason=all_skipped" if all_skipped else "",
            )
        )
        for line in format_human(args, result, known, new, args.kernel, args.version):
            print(line)

        evidence = []
        if args.console and os.path.isfile(args.console):
            evidence.extend(
                ["--- upstream console (first 3 lines) ---"]
                + first_lines(open(args.console, encoding="utf-8", errors="replace").read(), 3)
            )
        for failure in result["failures"]:
            if failure.name not in new and failure.name not in known:
                continue
            known_reason = reasons.get(failure.name)
            evidence.append(
                "--- %s: %s status=%s failed=%d broken=%d%s ---"
                % (
                    "known-fail" if known_reason else "new-fail",
                    failure.name,
                    failure.status,
                    failure.failed,
                    failure.broken,
                    " reason=%s" % known_reason if known_reason else "",
                )
            )
            if failure.note:
                evidence.append(failure.note)
            head = first_lines(failure.log, 3)
            if head:
                evidence.extend(head)
            evidence.extend(bad_lines(failure.log, 5))

        if evidence:
            print("===== UPSTREAM EVIDENCE =====")
            for line in evidence[: args.evidence_lines]:
                print(line)
            if len(evidence) > args.evidence_lines:
                print("... %d more evidence lines omitted" % (len(evidence) - args.evidence_lines))
            print("=============================")

        for name in new:
            kernel_regex = re.escape(args.kernel) if args.kernel else ".*"
            print("BASELINE_CANDIDATE\t%s\t%s\t%s\t%s\t<fill the reason>" % (
                args.tool, args.group, name, kernel_regex))

        return 0 if args.verdict == "PASS" else (2 if args.verdict == "UNKNOWN" else 1)
    except ReportError as err:
        message = re.sub(r"\s+", "_", str(err)) or "unknown"
        print(
            "UPSTREAM_RESULT passed=0 failed=0 skipped=0 tool=%s group=%s total=0 "
            "broken=0 new_fail=0 verdict=UNKNOWN parse_error=%s"
            % (args.tool, args.group, message)
        )
        print("===== UPSTREAM RESULT =====")
        print("tool      %s" % args.tool)
        print("group     %s" % args.group)
        print("error     %s" % err)
        print("verdict   UNKNOWN")
        print("====================")
        return 2
    except Exception as err:  # noqa: BLE001 - never lose the machine line
        message = re.sub(r"\s+", "_", "%s: %s" % (type(err).__name__, err)) or "unknown"
        print(
            "UPSTREAM_RESULT passed=0 failed=0 skipped=0 tool=%s group=%s total=0 "
            "broken=0 new_fail=0 verdict=UNKNOWN parse_error=internal_%s"
            % (args.tool, args.group, message)
        )
        print("===== UPSTREAM RESULT =====")
        print("tool      %s" % args.tool)
        print("group     %s" % args.group)
        print("error     %s: %s" % (type(err).__name__, err))
        print("verdict   UNKNOWN")
        print("====================")
        return 2


if __name__ == "__main__":
    sys.exit(main())
