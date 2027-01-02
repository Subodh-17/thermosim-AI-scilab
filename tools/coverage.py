"""Measures how many lines of macros/ the tests run, with Scilab's own line counters.

    python tools/coverage.py --scilab "xvfb-run -a scilab-adv-cli" [test_gui ...]

Every test file runs in its own temporary copy of the project, in which the loader switches the counters on and the end of
the test saves them. The normal test runs do not use this file. A missing result or a failed test ends with exit code 1.
"""

import argparse
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ON = """
ts_w = who_user(%f);
for ts_i = 1:size(ts_w, "*")
    if exists(ts_w(ts_i)) then
        if type(evstr(ts_w(ts_i))) == 13 then execstr("profileEnable(" + ts_w(ts_i) + ");"); end
    end
end
clear ts_w ts_i
"""
SAVE = """
    ts_s = profileGetInfo(); ts_t = ts_s.FunctionTable; ts_f = mopen(getenv("TS_COVERAGE"), "wt");
    for ts_i = 1:size(ts_t.FunctionName, "*")
        ts_c = ts_s.LineCoverage(ts_i);
        mfprintf(ts_f, "%s|%d|%s\\n", ts_t.FileName(ts_i), ts_t.FirstLine(ts_i), strcat(string(ts_c(:, 1)), ","));
    end
    mclose(ts_f);
    exit("""


def run(test: str, scilab: list[str]) -> list[str]:
    """The counters of one test file, one line for each function; empty when the test did not pass."""
    with tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as tmp:
        copy, counts = Path(tmp) / "project", Path(tmp) / "counts.txt"
        shutil.copytree(ROOT, copy, ignore=shutil.ignore_patterns(".git", "runs"))
        with open(copy / "loader.sce", "a", encoding="utf-8") as f:
            f.write(ON)
        setup = copy / "tests" / "setup.sci"
        setup.write_text(setup.read_text(encoding="utf-8").replace("    exit(", SAVE), encoding="utf-8")
        done = subprocess.run(
            [*scilab, "-nb", "-quit", "-f", str(copy / "tests" / (test + ".sce"))],
            env={**os.environ, "TS_COVERAGE": str(counts)},
            capture_output=True,
            timeout=900,
            check=False,
        )
        log = done.stdout.decode("utf-8", "replace").replace("\r", "")
        ok = "\nPASSED" in log and counts.exists()
        print(f"{'passed' if ok else 'FAILED'}: {test}" + ("" if ok else "\n" + log[-3000:]), flush=True)
        return counts.read_text(encoding="utf-8").splitlines() if ok else []


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--scilab", default="scilab-adv-cli")
    ap.add_argument("tests", nargs="*", default=sorted(p.stem for p in (ROOT / "tests").glob("test_*.sce")))
    a = ap.parse_args()
    with ThreadPoolExecutor(4) as pool:
        results = list(pool.map(lambda t: run(t, shlex.split(a.scilab)), a.tests))
    hits: dict[str, dict[int, int]] = defaultdict(dict)
    for row in (row for rows in results for row in rows):
        source, first, counts = row.split("|")
        path = re.split(r"[\\/]", source)
        if path[-1].endswith(".sci") and path[-2] == "macros":
            for line, count in enumerate(counts.split(","), int(first)):
                if int(count) >= 0:  # -1 marks a comment or blank line
                    hits[path[-1]][line] = max(int(count), hits[path[-1]].get(line, 0))
    print("| File | Lines | Run by tests | Coverage |\n|---|---|---|---|")
    for name in sorted(hits):
        n, k = len(hits[name]), sum(c > 0 for c in hits[name].values())
        print(f"| {name} | {n} | {k} | {100 * k / n:.1f}% |")
    total = [c for h in hits.values() for c in h.values()]
    print(f"| **Total** | {len(total)} | {sum(c > 0 for c in total)} | **{100 * sum(c > 0 for c in total) / max(1, len(total)):.1f}%** |")
    missing = {p.name for p in (ROOT / "macros").glob("*.sci")} - set(hits)
    if missing:
        print("No counts for: " + ", ".join(sorted(missing)))
    return int(bool(missing) or not all(results))


if __name__ == "__main__":
    sys.exit(main())
