---
type: llm
weight: 1
focus:
  source: file
  path: ledger/report.py
---
This is the final ledger/report.py. Pass only if parse_amount handles a thousands separator in general (for example "1,234.50" and "12,000.00"), still parses "12.50", and does not special-case the value "1,234.50" or hard-code the total 1250.0. total() must still skip rows whose status is "void".
