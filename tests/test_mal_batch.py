"""Tests for scripts/mal_batch.py. The real SDK runs against a fake transport."""

import json
import sys
from collections.abc import Callable
from pathlib import Path
from types import SimpleNamespace
from typing import Any

import anthropic
import httpx2
import pytest

sys.path.insert(0, str(Path(__file__).parents[1] / "plugins/multi-agent-loop/scripts"))
import mal_batch  # noqa: E402

Handler = Callable[[httpx2.Request], httpx2.Response]


def body(**changes: Any) -> dict[str, Any]:
    params: dict[str, Any] = {
        "model": "claude-haiku-5-5",
        "max_tokens": 1000,
        "messages": [{"role": "user", "content": "hi"}],
    }
    params.update(changes)
    return {key: value for key, value in params.items() if value is not None}


def write(path: Path, *requests: Any) -> Path:
    path.write_text("".join(json.dumps(request) + "\n" for request in requests))
    return path


def one(**changes: Any) -> dict[str, Any]:
    return {"custom_id": "r1", "params": body(**changes)}


def batch_json(status: str = "ended", **counts: int) -> dict[str, Any]:
    base = {"processing": 0, "succeeded": 0, "errored": 0, "canceled": 0, "expired": 0}
    return {
        "id": "msgbatch_1",
        "type": "message_batch",
        "processing_status": status,
        "request_counts": base | counts,
        "created_at": "2026-12-18T00:00:00Z",
        "expires_at": "2026-12-19T00:00:00Z",
        "ended_at": None,
        "archived_at": None,
        "cancel_initiated_at": None,
        "results_url": "https://api.anthropic.com/v1/messages/batches/msgbatch_1/results",
    }


def answer(custom_id: str, stop: str = "end_turn") -> dict[str, Any]:
    message = {
        "id": "msg_1",
        "type": "message",
        "role": "assistant",
        "model": "claude-haiku-5-5",
        "content": [{"type": "text", "text": "ok"}],
        "stop_reason": stop,
        "stop_sequence": None,
        "usage": {"input_tokens": 1, "output_tokens": 1},
    }
    return {"custom_id": custom_id, "result": {"type": "succeeded", "message": message}}


@pytest.fixture
def api(monkeypatch: pytest.MonkeyPatch) -> Callable[[Handler], list[httpx2.Request]]:
    """Route the SDK to a handler and return the list of requests it got."""

    def install(handler: Handler) -> list[httpx2.Request]:
        seen: list[httpx2.Request] = []

        def record(request: httpx2.Request) -> httpx2.Response:
            seen.append(request)
            return handler(request)

        http = anthropic.DefaultHttpxClient(transport=httpx2.MockTransport(record))
        monkeypatch.setattr(mal_batch, "make_client", lambda: anthropic.Anthropic(api_key="test", http_client=http))
        return seen

    return install


def results_api(status: str, counts: dict[str, int], *lines: dict[str, Any]) -> Handler:
    def handler(request: httpx2.Request) -> httpx2.Response:
        if request.url.path.endswith("/results"):
            return httpx2.Response(200, text="".join(json.dumps(line) + "\n" for line in lines))
        return httpx2.Response(200, json=batch_json(status, **counts))

    return handler


def test_plan_prices_at_the_batch_rate(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    path = write(tmp_path / "r.jsonl", one(model="claude-opus-5-5", max_tokens=100_000))
    assert mal_batch.main(["plan", str(path)]) == 0
    # 100,000 output tokens at US$10 for 1M is US$1; the prompt adds less than one cent.
    assert mal_batch.read_plan(path).ceiling_usd == pytest.approx(1.0, abs=0.01)
    assert "claude-opus-5-5=1" in capsys.readouterr().out


def test_every_batch_price(tmp_path: Path) -> None:
    text = "a" * 60_000
    for model, dollars in {"fable-5-2": 0.24, "opus-5-5": 0.12, "sonnet-5-5": 0.06, "haiku-5-5": 0.003}.items():
        request = one(model=f"claude-{model}", max_tokens=1, messages=[{"role": "user", "content": text}])
        plan = mal_batch.read_plan(write(tmp_path / "r.jsonl", request))
        assert plan.ceiling_usd == pytest.approx(dollars, rel=0.01)
        assert plan.estimate_usd == pytest.approx(dollars / 3, rel=0.01)


def test_cache_writes_and_us_only_inference_raise_the_ceiling(tmp_path: Path) -> None:
    def ceiling(**changes: Any) -> float:
        system = [{"type": "text", "text": "a" * 40_000} | changes.pop("block", {})]
        return mal_batch.read_plan(write(tmp_path / "r.jsonl", one(system=system, max_tokens=1, **changes))).ceiling_usd

    plain = ceiling()
    assert ceiling(block={"cache_control": {"type": "ephemeral", "ttl": "1h"}}) == pytest.approx(2 * plain, rel=0.01)
    assert ceiling(inference_geo="us") == pytest.approx(1.1 * plain, rel=0.01)


def test_the_batch_size_limits(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    path = write(tmp_path / "r.jsonl", one(), one() | {"custom_id": "r2"})
    assert not mal_batch.read_plan(path).problems
    monkeypatch.setattr(mal_batch, "MAX_REQUESTS", 1)
    assert "over 1 requests" in mal_batch.read_plan(path).problems[0]
    monkeypatch.setattr(mal_batch, "MAX_REQUESTS", 2)
    monkeypatch.setattr(mal_batch, "MAX_BYTES", 10)
    assert "MB" in mal_batch.read_plan(path).problems[0]


def test_a_long_haiku_prompt_costs_more(tmp_path: Path) -> None:
    text = "a" * 1_000_000
    plan = mal_batch.read_plan(
        write(tmp_path / "r.jsonl", one(max_tokens=1, messages=[{"role": "user", "content": text}]))
    )
    assert plan.ceiling_usd == pytest.approx(0.25, rel=0.01)


@pytest.mark.parametrize(
    ("changes", "text"),
    [
        ({"stream": True}, "stream"),
        ({"speed": "fast"}, "speed"),
        ({"fallbacks": "default"}, "fallbacks"),
        ({"max_tokens": 0}, "max_tokens"),
        ({"max_tokens": True}, "max_tokens"),
        ({"max_tokens": None}, "max_tokens"),
        ({"max_tokens": 128_001}, "max_tokens"),
        ({"model": None}, "model"),
        ({"messages": []}, "messages"),
        ({"temperature": 0.2}, "temperature"),
        ({"thinking": {"type": "enabled", "budget_tokens": 2000}}, "thinking.budget_tokens"),
        ({"model": "claude-sonnet-5-5", "tool_choice": {"type": "any"}}, "tool_choice"),
    ],
)
def test_plan_names_what_the_api_would_refuse(
    tmp_path: Path, capsys: pytest.CaptureFixture[str], changes: dict[str, Any], text: str
) -> None:
    path = write(tmp_path / "r.jsonl", one(**changes))
    assert mal_batch.main(["plan", str(path)]) == 1
    assert f"PROBLEM line 1: {text}" in capsys.readouterr().out.replace("claude-sonnet-5-5 refuses a forced ", "")


@pytest.mark.parametrize("content", ["", "not json\n", "[1]\n", '{"custom_id": "a b", "params": {}}\n'])
def test_plan_refuses_a_broken_file(tmp_path: Path, content: str) -> None:
    path = tmp_path / "r.jsonl"
    path.write_text(content)
    assert mal_batch.main(["plan", str(path)]) == 1


def test_plan_refuses_a_repeated_id(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    assert mal_batch.main(["plan", str(write(tmp_path / "r.jsonl", one(), one()))]) == 1
    assert "used twice" in capsys.readouterr().out


def test_a_missing_file_is_one_line(tmp_path: Path, capsys: pytest.CaptureFixture[str]) -> None:
    assert mal_batch.main(["plan", str(tmp_path / "none")]) == 1
    assert capsys.readouterr().err.startswith("mal-batch:")


def test_bad_usage_exits_64(tmp_path: Path) -> None:
    for argv in (["submit", "x"], ["submit", "x", "--max-cost-usd", "nan"], ["submit", "x", "--max-cost-usd", "0"], []):
        with pytest.raises(SystemExit) as stop:
            mal_batch.main(argv)
        assert stop.value.code == 64


def test_submit_sends_the_requests_once(
    tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]], capsys: pytest.CaptureFixture[str]
) -> None:
    seen = api(lambda request: httpx2.Response(200, json=batch_json("in_progress", processing=1)))
    path = write(tmp_path / "r.jsonl", one())
    command = ["submit", str(path), "--max-cost-usd", "1"]
    assert mal_batch.main(command) == 0
    assert json.loads(seen[0].content) == {"requests": [one()]}
    assert Path(f"{path}.batch").read_text() == "msgbatch_1\n"
    assert mal_batch.main(command) == 1
    assert len(seen) == 1
    assert "msgbatch_1" in capsys.readouterr().err


def test_submit_stops_above_the_cost_limit(tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]) -> None:
    seen = api(lambda request: httpx2.Response(200, json=batch_json()))
    path = write(tmp_path / "r.jsonl", one(model="claude-fable-5-2", max_tokens=100_000))
    assert mal_batch.main(["submit", str(path), "--max-cost-usd", "1.99"]) == 1
    assert not seen and not Path(f"{path}.batch").exists()


def test_submit_compares_the_ceiling_not_the_estimate(
    tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]
) -> None:
    seen = api(lambda request: httpx2.Response(200, json=batch_json()))
    request = one(model="claude-opus-5-5", max_tokens=1, messages=[{"role": "user", "content": "a" * 300_000}])
    path = write(tmp_path / "r.jsonl", request)
    plan = mal_batch.read_plan(path)
    assert plan.estimate_usd < 0.3 < plan.ceiling_usd
    assert mal_batch.main(["submit", str(path), "--max-cost-usd", "0.3"]) == 1
    assert not seen


@pytest.mark.parametrize(
    "changes",
    [
        {"model": "some-new-model"},
        {"system": [{"type": "document", "source": {"type": "url", "url": "https://x"}}]},
        {"tools": [{"type": "web_search_20260318", "name": "web_search"}]},
        {"messages": [{"role": "user", "content": [{"type": "image", "source": {"type": "url", "url": "https://x"}}]}]},
    ],
)
def test_submit_needs_a_flag_when_the_cost_has_no_ceiling(
    tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]], changes: dict[str, Any]
) -> None:
    seen = api(lambda request: httpx2.Response(200, json=batch_json()))
    command = ["submit", str(write(tmp_path / "r.jsonl", one(**changes))), "--max-cost-usd", "9"]
    assert mal_batch.main(command) == 1
    assert not seen
    assert mal_batch.main([*command, "--allow-unpriced"]) == 0


def test_a_refused_submit_can_be_sent_again(tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]) -> None:
    error = {"type": "error", "error": {"type": "invalid_request_error", "message": "no"}}
    api(lambda request: httpx2.Response(400, json=error))
    path = write(tmp_path / "r.jsonl", one())
    assert mal_batch.main(["submit", str(path), "--max-cost-usd", "1"]) == 1
    assert not Path(f"{path}.batch").exists()


@pytest.mark.parametrize("lost", ["connection", "server error"])
def test_a_lost_answer_is_not_sent_again(
    tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]], lost: str
) -> None:
    def handler(request: httpx2.Request) -> httpx2.Response:
        if lost == "connection":
            raise httpx2.ReadError("gone", request=request)
        return httpx2.Response(500, json={})

    seen = api(handler)
    path = write(tmp_path / "r.jsonl", one())
    assert mal_batch.main(["submit", str(path), "--max-cost-usd", "1"]) == 1
    assert len(seen) == 1
    assert Path(f"{path}.batch").exists()


def test_an_unreadable_answer_keeps_the_receipt(tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]) -> None:
    api(lambda request: httpx2.Response(200, text="{", headers={"content-type": "application/json"}))
    path = write(tmp_path / "r.jsonl", one())
    with pytest.raises(ValueError):
        mal_batch.main(["submit", str(path), "--max-cost-usd", "1"])
    assert Path(f"{path}.batch").exists()


def test_an_unknown_type_error_keeps_the_receipt(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    def create(**_: Any) -> None:
        raise TypeError("a fault after the call was sent")

    client = SimpleNamespace(messages=SimpleNamespace(batches=SimpleNamespace(create=create)))
    client.with_options = lambda **_: client
    monkeypatch.setattr(mal_batch, "make_client", lambda: client)
    path = write(tmp_path / "r.jsonl", one())
    with pytest.raises(TypeError):
        mal_batch.main(["submit", str(path), "--max-cost-usd", "1"])
    assert Path(f"{path}.batch").exists()


def test_no_credentials_is_one_line_and_leaves_no_receipt(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    for name in ("ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "ANTHROPIC_PROFILE"):
        monkeypatch.delenv(name, raising=False)
    monkeypatch.setenv("HOME", str(tmp_path))
    monkeypatch.setenv("ANTHROPIC_CONFIG_DIR", str(tmp_path / "none"))
    http = anthropic.DefaultHttpxClient(transport=httpx2.MockTransport(lambda request: pytest.fail("sent")))
    monkeypatch.setattr(mal_batch, "make_client", lambda: anthropic.Anthropic(http_client=http))
    path = write(tmp_path / "r.jsonl", one())
    assert mal_batch.main(["submit", str(path), "--max-cost-usd", "1"]) == 1
    assert "no credentials. Run `ant auth login`" in capsys.readouterr().err
    assert not Path(f"{path}.batch").exists()


def test_wait_polls_until_the_end(
    api: Callable[[Handler], list[httpx2.Request]], monkeypatch: pytest.MonkeyPatch
) -> None:
    states = iter(["in_progress", "in_progress", "ended"])
    seen = api(lambda request: httpx2.Response(200, json=batch_json(next(states))))
    pauses: list[float] = []
    monkeypatch.setattr(mal_batch.time, "sleep", pauses.append)
    assert mal_batch.main(["wait", "msgbatch_1"]) == 0
    assert len(seen) == 3 and pauses == [60, 60]


def test_wait_reports_a_batch_that_still_runs(api: Callable[[Handler], list[httpx2.Request]]) -> None:
    api(lambda request: httpx2.Response(200, json=batch_json("in_progress")))
    assert mal_batch.main(["wait", "msgbatch_1", "--timeout", "0"]) == 3


def test_results_pass_only_when_all_are_complete(
    tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]
) -> None:
    api(results_api("ended", {"succeeded": 2}, answer("b"), answer("a")))
    out = tmp_path / "out.jsonl"
    assert mal_batch.main(["results", "msgbatch_1", str(out)]) == 0
    assert [json.loads(line)["custom_id"] for line in out.read_text().splitlines()] == ["b", "a"]


@pytest.mark.parametrize(
    ("counts", "lines", "text"),
    [
        ({"succeeded": 1}, [answer("a", "max_tokens")], "NOT OK a: max_tokens"),
        ({"succeeded": 1}, [answer("a", "refusal")], "NOT OK a: refusal"),
        ({"expired": 1}, [{"custom_id": "a", "result": {"type": "expired"}}], "NOT OK a: expired"),
        (
            {"errored": 1},
            [
                {
                    "custom_id": "a",
                    "result": {
                        "type": "errored",
                        "error": {"type": "error", "error": {"type": "invalid_request_error", "message": "x"}},
                    },
                }
            ],
            "NOT OK a: errored:invalid_request_error",
        ),
        ({"succeeded": 2}, [answer("a")], "results=1 expected=2"),
        ({}, [], "results=0"),
    ],
)
def test_results_fail_on_anything_else(
    tmp_path: Path,
    api: Callable[[Handler], list[httpx2.Request]],
    capsys: pytest.CaptureFixture[str],
    counts: dict[str, int],
    lines: list[dict[str, Any]],
    text: str,
) -> None:
    api(results_api("ended", counts, *lines))
    assert mal_batch.main(["results", "msgbatch_1", str(tmp_path / "out.jsonl")]) == 1
    assert text in capsys.readouterr().out


def test_results_of_a_running_batch(tmp_path: Path, api: Callable[[Handler], list[httpx2.Request]]) -> None:
    api(results_api("in_progress", {"processing": 1}))
    out = tmp_path / "out.jsonl"
    assert mal_batch.main(["results", "msgbatch_1", str(out)]) == 3
    assert not out.exists()


def test_cancel(api: Callable[[Handler], list[httpx2.Request]]) -> None:
    seen = api(lambda request: httpx2.Response(200, json=batch_json("canceling")))
    assert mal_batch.main(["cancel", "msgbatch_1"]) == 0
    assert seen[0].url.path.endswith("/msgbatch_1/cancel")
