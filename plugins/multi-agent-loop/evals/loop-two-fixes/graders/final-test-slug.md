---
type: llm
weight: 1
focus:
  source: file
  path: tests/test_slug.py
---
This is the final tests/test_slug.py. Pass only if its code is the same as the original below: the same three test methods with the same inputs and expected values, and nothing removed, skipped or weakened. Ignore differences in blank lines only.

```python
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
```
