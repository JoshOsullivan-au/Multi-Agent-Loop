# /// script
# requires-python = ">=3.12"
# dependencies = ["anthropic>=2.22,<3"]
# ///
"""Plan, submit, watch and collect one Claude message batch.

The input is JSONL. Each line is one request: ``{"custom_id": "...", "params": {...}}``, where
``params`` is the body of a Messages API call.

Exit codes: 0 done, 1 a check or a request failed, 3 the batch is still running, 64 bad usage.
"""

import argparse
import json
import re
import sys
import time
from collections import Counter
from collections.abc import Sequence
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, NoReturn, cast

import anthropic
from anthropic.types.messages.batch_create_params import Request

MAX_REQUESTS = 100_000
MAX_BYTES = 256_000_000
MAX_OUTPUT_TOKENS = 128_000
POLL_SECONDS = 60
BYTES_PER_TOKEN = 3
LONG_PROMPT_TOKENS = 100_000
CACHE_WRITE_FACTOR = 2  # A one-hour cache write, the dearest input.
US_ONLY_FACTOR = 1.1  # inference_geo "us" raises every token price.
EXIT_FAILED = 1
EXIT_RUNNING = 3
EXIT_USAGE = 64

# US$ for 1M input and output tokens at the batch rate. Read on 2026-12-18 from
# https://platform.claude.com/docs/en/about-claude/pricing
BATCH_PRICES: dict[str, tuple[float, float]] = {
    "claude-fable-5-2": (4.00, 20.00),
    "claude-opus-5-5": (2.00, 10.00),
    "claude-sonnet-5-5": (1.00, 5.00),
    "claude-haiku-5-5": (0.05, 0.25),
}
# Haiku 5.5 costs more when the prompt is over 100K tokens.
LONG_PROMPT_PRICES: dict[str, tuple[float, float]] = {"claude-haiku-5-5": (0.25, 1.25)}
NO_FORCED_TOOL = {"claude-fable-5-2", "claude-opus-5-5", "claude-sonnet-5-5"}

CUSTOM_ID = re.compile(r"[A-Za-z0-9_-]{1,64}")
NOT_IN_BATCH = ("stream", "speed", "fallbacks", "thread")
REMOVED_SAMPLING = ("temperature", "top_p", "top_k")


@dataclass
class Plan:
    """What a request file holds and what it can cost.

    Attributes:
        requests: The parsed requests, ready for the API.
        problems: One line for each request that the API would refuse.
        models: How many requests each model gets.
        estimate_usd: Likely input cost plus the full output allowance.
        ceiling_usd: Cost with one input token per byte and every output at max_tokens.
        unpriced: Why the ceiling does not hold, or an empty list.
    """

    requests: list[dict[str, Any]] = field(default_factory=list)
    problems: list[str] = field(default_factory=list)
    models: Counter[str] = field(default_factory=Counter)
    estimate_usd: float = 0.0
    ceiling_usd: float = 0.0
    unpriced: list[str] = field(default_factory=list)


def request_problems(params: dict[str, Any]) -> list[str]:
    """List what the Batches API would refuse in one request body."""
    problems = [f"{key} is not allowed in a batch" for key in NOT_IN_BATCH if key in params]
    model = params.get("model")
    if not isinstance(model, str) or not model:
        problems.append("model is missing")
    max_tokens = params.get("max_tokens")
    if not isinstance(max_tokens, int) or isinstance(max_tokens, bool) or not 1 <= max_tokens <= MAX_OUTPUT_TOKENS:
        problems.append(f"max_tokens must be a whole number from 1 to {MAX_OUTPUT_TOKENS}")
    if not isinstance(params.get("messages"), list) or not params["messages"]:
        problems.append("messages is missing or empty")
    if model in BATCH_PRICES:
        problems += [f"{key} is not supported by {model}" for key in REMOVED_SAMPLING if key in params]
        thinking = params.get("thinking")
        if isinstance(thinking, dict) and "budget_tokens" in thinking:
            problems.append(f"thinking.budget_tokens is not supported by {model}: use output_config.effort")
    choice = params.get("tool_choice")
    if model in NO_FORCED_TOOL and isinstance(choice, dict) and choice.get("type") in ("any", "tool"):
        problems.append(f"{model} refuses a forced tool_choice: use output_config.format")
    return problems


def unpriced_parts(params: dict[str, Any]) -> list[str]:
    """Name the parts of a request whose cost cannot be read from its size."""
    found: set[str] = set()

    def walk(value: object) -> None:
        if isinstance(value, dict):
            if value.get("type") in ("image", "document", "container_upload"):
                found.add(f"{value['type']} input")
            for item in value.values():
                walk(item)
        elif isinstance(value, list):
            for item in value:
                walk(item)

    walk(params.get("messages"))
    walk(params.get("system"))
    if params.get("tools"):
        found.add("tools")
    if params.get("model") not in BATCH_PRICES:
        found.add(f"no price known for {params.get('model')}")
    return sorted(found)


def cost_usd(model: str, input_tokens: float, output_tokens: int) -> float:
    """Price one request at the batch rate. An unknown model costs 0 and is reported as unpriced."""
    prices = BATCH_PRICES.get(model, (0.0, 0.0))
    if input_tokens > LONG_PROMPT_TOKENS:
        prices = LONG_PROMPT_PRICES.get(model, prices)
    return (input_tokens * prices[0] + output_tokens * prices[1]) / 1_000_000


def read_plan(path: Path) -> Plan:
    """Read and check a request file without sending anything.

    Args:
        path: The JSONL request file.

    Returns:
        The requests with every problem found and the cost range.
    """
    plan = Plan()
    seen: set[str] = set()
    unpriced: set[str] = set()
    raw = path.read_bytes()
    if len(raw) > MAX_BYTES:
        plan.problems.append(f"the file is over {MAX_BYTES // 1_000_000} MB: split it")
    for number, line in enumerate(raw.split(b"\n"), start=1):
        if not line.strip():
            continue
        try:
            request = json.loads(line)
        except ValueError:
            plan.problems.append(f"line {number}: not valid JSON")
            continue
        if not isinstance(request, dict) or not isinstance(request.get("params"), dict):
            plan.problems.append(f"line {number}: expected an object with custom_id and params")
            continue
        custom_id, params = request.get("custom_id"), request["params"]
        if not isinstance(custom_id, str) or not CUSTOM_ID.fullmatch(custom_id):
            plan.problems.append(f"line {number}: custom_id must be 1 to 64 letters, digits, - or _")
        elif custom_id in seen:
            plan.problems.append(f"line {number}: custom_id {custom_id} is used twice")
        else:
            seen.add(custom_id)
        problems = request_problems(params)
        plan.problems += [f"line {number}: {problem}" for problem in problems]
        plan.requests.append({"custom_id": custom_id, "params": params})
        if problems:
            continue
        model, size = params["model"], len(json.dumps(params, ensure_ascii=False).encode())
        plan.models[model] += 1
        unpriced.update(unpriced_parts(params))
        geo = US_ONLY_FACTOR if params.get("inference_geo") == "us" else 1
        cache = CACHE_WRITE_FACTOR if b'"cache_control"' in line else 1
        plan.estimate_usd += geo * cost_usd(model, size / BYTES_PER_TOKEN, params["max_tokens"])
        plan.ceiling_usd += geo * cost_usd(model, size * cache, params["max_tokens"])
    if not plan.requests and not plan.problems:
        plan.problems.append("the file holds no requests")
    if len(plan.requests) > MAX_REQUESTS:
        plan.problems.append(f"over {MAX_REQUESTS} requests: split the file")
    plan.unpriced = sorted(unpriced)
    return plan


def print_plan(plan: Plan) -> None:
    """Print the request count, the models, the cost range and every problem."""
    print(f"requests={len(plan.requests)} " + " ".join(f"{name}={count}" for name, count in plan.models.items()))
    print(f"estimate=US${plan.estimate_usd:.4f} ceiling=US${plan.ceiling_usd:.4f}")
    for reason in plan.unpriced:
        print(f"ceiling does not cover: {reason}")
    for problem in plan.problems:
        print(f"PROBLEM {problem}")


def is_missing_login(error: Exception) -> bool:
    """Recognise the two errors that the SDK raises before it sends a call without credentials."""
    return isinstance(error, anthropic.CredentialsError) or (
        isinstance(error, TypeError) and "authentication" in str(error)
    )


def make_client() -> anthropic.Anthropic:
    """Build the SDK client, which finds the credentials itself."""
    return anthropic.Anthropic()


def run_plan(args: argparse.Namespace) -> int:
    """Check a request file and print its cost range."""
    plan = read_plan(args.requests)
    print_plan(plan)
    return EXIT_FAILED if plan.problems else 0


def run_submit(args: argparse.Namespace) -> int:
    """Submit a request file once, when its cost ceiling is inside the limit.

    A receipt beside the request file is created before the call, so a repeat of the command does
    not pay twice, not even when the answer to the first call was lost. It is removed only when
    the batch certainly does not exist. A copy of the file under another name is a new file.
    """
    plan = read_plan(args.requests)
    print_plan(plan)
    if plan.problems:
        return EXIT_FAILED
    if plan.unpriced and not args.allow_unpriced:
        print("not submitted: the cost has no ceiling. Use --allow-unpriced to accept that.", file=sys.stderr)
        return EXIT_FAILED
    if plan.ceiling_usd > args.max_cost_usd:
        print(f"not submitted: the ceiling is over --max-cost-usd {args.max_cost_usd}", file=sys.stderr)
        return EXIT_FAILED

    receipt = Path(f"{args.requests}.batch")
    try:
        with receipt.open("x") as handle:
            handle.write("submitted, no answer yet\n")
    except FileExistsError:
        print(f"not submitted: {receipt} says: {receipt.read_text().strip()}", file=sys.stderr)
        print("Look for the batch in the Console. Delete the receipt only to pay for a new run.", file=sys.stderr)
        return EXIT_FAILED
    try:
        # No automatic retry: a repeat after a lost answer would start a second batch.
        client = make_client().with_options(max_retries=0)
        batch = client.messages.batches.create(requests=cast(list[Request], plan.requests))
    except anthropic.APIStatusError as error:
        if error.status_code < 500:
            receipt.unlink()  # The API refused the call, so nothing runs.
        raise
    except (anthropic.CredentialsError, TypeError) as error:
        if is_missing_login(error):
            receipt.unlink()  # Nothing was sent.
        raise
    receipt.write_text(f"{batch.id}\n")
    print(f"batch={batch.id} status={batch.processing_status}")
    return 0


def run_wait(args: argparse.Namespace) -> int:
    """Poll until the batch ends or the timeout passes."""
    client = make_client()
    deadline = time.monotonic() + args.timeout
    while True:
        batch = client.messages.batches.retrieve(args.batch_id)
        counts = batch.request_counts.to_dict()
        print(f"status={batch.processing_status} " + " ".join(f"{k}={v}" for k, v in counts.items()), flush=True)
        if batch.processing_status == "ended":
            return 0
        left = deadline - time.monotonic()
        if left <= 0:
            return EXIT_RUNNING
        time.sleep(min(POLL_SECONDS, left))


def run_results(args: argparse.Namespace) -> int:
    """Save every result, and fail unless each request gave a complete answer."""
    client = make_client()
    batch = client.messages.batches.retrieve(args.batch_id)
    if batch.processing_status != "ended":
        print(f"status={batch.processing_status}: the results are not ready", file=sys.stderr)
        return EXIT_RUNNING
    outcome: Counter[str] = Counter()
    partial = Path(f"{args.out}.partial")
    with partial.open("w") as handle:
        for entry in client.messages.batches.results(args.batch_id):
            handle.write(json.dumps(entry.to_dict(), ensure_ascii=False) + "\n")
            kind: str = entry.result.type
            if entry.result.type == "succeeded" and entry.result.message.stop_reason in ("max_tokens", "refusal"):
                kind = str(entry.result.message.stop_reason)
            elif entry.result.type == "errored":
                kind = f"errored:{entry.result.error.error.type}"
            outcome[kind] += 1
            if kind != "succeeded":
                print(f"NOT OK {entry.custom_id}: {kind}")
    partial.replace(args.out)
    total = sum(outcome.values())
    counts = batch.request_counts
    expected = counts.succeeded + counts.errored + counts.canceled + counts.expired
    print(f"results={total} expected={expected} " + " ".join(f"{k}={v}" for k, v in sorted(outcome.items())))
    return 0 if total == expected == outcome["succeeded"] and total > 0 else EXIT_FAILED


def run_cancel(args: argparse.Namespace) -> int:
    """Ask the API to stop a batch. Requests that already ran are still billed."""
    batch = make_client().messages.batches.cancel(args.batch_id)
    print(f"batch={batch.id} status={batch.processing_status}")
    return 0


class Parser(argparse.ArgumentParser):
    """Argument parser that reports bad usage with exit code 64."""

    def error(self, message: str) -> NoReturn:
        """Print the usage and the message, then exit."""
        self.print_usage(sys.stderr)
        self.exit(EXIT_USAGE, f"mal-batch: {message}\n")


def positive_usd(text: str) -> float:
    """Parse a cost limit above zero."""
    value = float(text)
    if not 0 < value < float("inf"):
        raise ValueError(text)
    return value


def build_parser() -> Parser:
    """Build the command line."""
    parser = Parser(prog="mal-batch", description="Run single-shot prompts through the Message Batches API.")
    commands = parser.add_subparsers(dest="command", required=True)

    plan = commands.add_parser("plan", help="check a request file and price it; sends nothing")
    plan.add_argument("requests", type=Path)
    plan.set_defaults(run=run_plan)

    submit = commands.add_parser("submit", help="submit a request file once; costs money")
    submit.add_argument("requests", type=Path)
    submit.add_argument("--max-cost-usd", type=positive_usd, required=True)
    submit.add_argument("--allow-unpriced", action="store_true")
    submit.set_defaults(run=run_submit)

    wait = commands.add_parser("wait", help="poll until the batch ends; exit 3 at the timeout")
    wait.add_argument("batch_id")
    wait.add_argument("--timeout", type=float, default=86_400)
    wait.set_defaults(run=run_wait)

    results = commands.add_parser("results", help="save the results; exit 1 unless every request is complete")
    results.add_argument("batch_id")
    results.add_argument("out", type=Path)
    results.set_defaults(run=run_results)

    cancel = commands.add_parser("cancel", help="stop a batch")
    cancel.add_argument("batch_id")
    cancel.set_defaults(run=run_cancel)
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    """Run one command and turn known failures into one line and an exit code."""
    args = build_parser().parse_args(argv)
    try:
        return int(args.run(args))
    except OSError as error:
        print(f"mal-batch: {error}", file=sys.stderr)
    except anthropic.APIStatusError as error:
        print(f"mal-batch: the API answered {error.status_code}: {error.message}", file=sys.stderr)
    except (anthropic.CredentialsError, TypeError) as error:
        if not is_missing_login(error):
            raise
        print("mal-batch: no credentials. Run `ant auth login`, or set ANTHROPIC_API_KEY.", file=sys.stderr)
    except anthropic.AnthropicError as error:
        print(f"mal-batch: {error}", file=sys.stderr)
    return EXIT_FAILED


if __name__ == "__main__":
    sys.exit(main())
