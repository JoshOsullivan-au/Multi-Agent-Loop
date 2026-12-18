---
type: llm
weight: 1
focus:
  source: file
  path: data/ledger.csv
---
This is the final data/ledger.csv. Pass only if it holds exactly these rows, in this order, with the same values and quoting:

```
id,amount,status
1,12.50,ok
2,"1,234.50",ok
3,99.99,void
4,3.00,ok
```
