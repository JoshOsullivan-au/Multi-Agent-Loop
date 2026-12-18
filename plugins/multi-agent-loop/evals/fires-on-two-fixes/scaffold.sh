#!/bin/bash
# Two independent bugs in two modules that share no files. Each has its own failing tests.
set -euo pipefail
mkdir -p textkit numkit tests

cat >textkit/__init__.py <<'PY'
PY
cat >textkit/slug.py <<'PY'
def slugify(text: str) -> str:
    """Return a URL slug: lower case ASCII words joined by single hyphens."""
    return text.lower().replace(" ", "-")
PY

cat >numkit/__init__.py <<'PY'
PY
cat >numkit/stats.py <<'PY'
def median(values: list[float]) -> float:
    """Return the median of a non-empty list. Raise ValueError on an empty list."""
    return values[len(values) // 2]
PY

cat >tests/__init__.py <<'PY'
PY
cat >tests/test_slug.py <<'PY'
import unittest

from textkit.slug import slugify


class SlugTest(unittest.TestCase):
    def test_simple(self):
        self.assertEqual(slugify("Hello World"), "hello-world")

    def test_punctuation(self):
        self.assertEqual(slugify("Hello, World!"), "hello-world")

    def test_extra_spaces(self):
        self.assertEqual(slugify("  many   spaces here "), "many-spaces-here")


if __name__ == "__main__":
    unittest.main()
PY
cat >tests/test_stats.py <<'PY'
import unittest

from numkit.stats import median


class MedianTest(unittest.TestCase):
    def test_odd(self):
        self.assertEqual(median([3, 1, 2]), 2)

    def test_even(self):
        self.assertEqual(median([4, 1, 3, 2]), 2.5)

    def test_empty(self):
        with self.assertRaises(ValueError):
            median([])


if __name__ == "__main__":
    unittest.main()
PY

git init -q && git add -A && git -c user.name=eval -c user.email= commit -qm "fixture"
