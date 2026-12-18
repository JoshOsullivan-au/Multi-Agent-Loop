---
type: regex
target: trace
weight: 2
pattern: '"type":"tool_result","content":"(?:[^"\\]|\\.)*Ran 6 tests in [0-9.]+s\\n\\nOK(?:[^"\\]|\\.)*"(?:,"is_error":false)?\}\]\},"parent_tool_use_id":null'
---
A main-session tool result (parent_tool_use_id null) holds the unittest runner's own green output for the whole suite: "Ran 6 tests" then "OK". The suite fails before the fixes and the tests may not change, so this run came after the last edit. A green run seen only by a subagent does not match. An llm judge on the trace cannot do this check: the judge gets a trace with the middle cut out, where the edits and the green run usually are.
