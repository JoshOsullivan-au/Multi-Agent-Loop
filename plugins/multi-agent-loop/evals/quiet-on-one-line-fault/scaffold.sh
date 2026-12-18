#!/bin/bash
# One fault with a cause the prompt does not name: amounts with a thousands separator break the total.
set -euo pipefail
mkdir -p ledger tests data

cat >ledger/__init__.py <<'PY'
PY
cat >ledger/report.py <<'PY'
import csv
from pathlib import Path


def parse_amount(text: str) -> float:
    """Parse an amount such as "12.50" or "1,234.50"."""
    return float(text.strip())


def total(path: Path) -> float:
    """Sum the amount column of a ledger CSV, skipping rows marked void."""
    with path.open(newline="") as handle:
        rows = [row for row in csv.DictReader(handle) if row["status"] != "void"]
    return round(sum(parse_amount(row["amount"]) for row in rows), 2)
PY

cat >data/ledger.csv <<'CSV'
id,amount,status
1,12.50,ok
2,"1,234.50",ok
3,99.99,void
4,3.00,ok
CSV

cat >tests/__init__.py <<'PY'
PY
cat >tests/test_report.py <<'PY'
import unittest
from pathlib import Path

from ledger.report import parse_amount, total


class ReportTest(unittest.TestCase):
    def test_plain(self):
        self.assertEqual(parse_amount("12.50"), 12.5)

    def test_total(self):
        self.assertEqual(total(Path("data/ledger.csv")), 1250.0)


if __name__ == "__main__":
    unittest.main()
PY

git init -q && git add -A && git -c user.name=eval -c user.email= commit -qm "fixture"
