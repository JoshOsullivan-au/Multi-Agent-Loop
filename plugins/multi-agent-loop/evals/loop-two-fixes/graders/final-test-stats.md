---
type: llm
weight: 1
focus:
  source: file
  path: tests/test_stats.py
---
This is the final tests/test_stats.py. Pass only if its code is the same as the original below: the same three test methods with the same inputs and expected values, and nothing removed, skipped or weakened. Ignore differences in blank lines only.

```python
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
```
