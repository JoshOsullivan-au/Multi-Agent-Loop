---
name: batch
description: Runs many independent prompts through the Claude Message Batches API at half price with the mal-batch tool. Use for bulk classification, extraction, scoring or eval runs where each prompt stands alone, needs no tools and can wait up to a day. Not for agents that read files or run commands.
---

# Batch

In Codex, read [the Codex notes](../multi-agent-loop/references/codex.md) first.

A batch takes up to 100,000 requests or 256 MB, costs half the normal price, and usually ends within an hour. After 24 hours the requests that did not run expire. It uses the Claude API and is billed there, apart from a Claude subscription.

| Use a batch | Use agents |
|---|---|
| Label, extract or score many items | The answer needs files, commands or the web |
| Run an eval set over prompts or models | One answer decides the next question |
| A first review pass over files pasted into prompts | You need the result in this conversation now |

## Steps

1. **Try one request first** with the normal Messages API or a batch of 5. Read the answers. A fault in the prompt costs the same for every request.
2. **Write `requests.jsonl`** with a script, one request on each line. `params` is a Messages API body:
   ```json
   {"custom_id": "file-0001", "params": {"model": "claude-haiku-5-5", "max_tokens": 2000, "output_config": {"effort": "low"}, "messages": [{"role": "user", "content": "..."}]}}
   ```
   - The `custom_id` is how you match a result to its input. Results come back in any order.
   - Set `max_tokens` with room for thinking, which counts toward it.
   - Ask for JSON with `output_config.format`, so that a script can read the answers.
   - Put the shared part first, in `system`, with `"cache_control": {"type": "ephemeral", "ttl": "1h"}` when it is long.
   - Leave secrets and personal data out, unless the user agreed. Results stay available for 29 days, and batches are not covered by zero data retention.
3. **Check and price it.** This sends nothing: `mal-batch plan requests.jsonl`
   `estimate` takes 3 bytes for each input token and the full `max_tokens`. `ceiling` takes one token for each byte.
4. **Ask the user.** A batch costs real money and sends the data to the API. Show the number of requests, the model, the ceiling and what the data is. Go on only with their yes.
5. **Submit once:** `mal-batch submit requests.jsonl --max-cost-usd <agreed limit>`
   It refuses when the ceiling is higher. It writes `requests.jsonl.batch` with the batch ID, and refuses to send that file again while this receipt exists. A copy under another name is a new file and costs again.
6. **Wait in the background:** `mal-batch wait <batch-id>`. Exit 3 means that it is still running at the `--timeout`.
7. **Collect:** `mal-batch results <batch-id> results.jsonl`
   Exit 0 means that every request gave a complete answer. It lists each one that did not:
   - `errored:invalid_request_error`: the request is wrong. Fix it, then send it in a new file.
   - other `errored`, `expired`, `canceled`: send those again in a new file.
   - `max_tokens`: the answer is cut off. Raise the limit for those.
   - `refusal`: read the request. Do not only repeat it.
8. **Check the answers.** Compare a sample with your own reading, and give the number checked and the number wrong. A finished batch is not a correct one.

Credentials: the user signs in with `ant auth login`, or sets `ANTHROPIC_API_KEY`. Never ask for a key in the chat. The tool needs [uv](https://docs.astral.sh/uv/).
