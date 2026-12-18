"""A stand-in for the Responses API that plays fixed turns, so the real Codex CLI runs the real hooks."""

import json
import sys
import time
from collections.abc import Iterator
from http.server import BaseHTTPRequestHandler
from itertools import count
from pathlib import Path
from socketserver import ThreadingTCPServer
from typing import Any

Item = dict[str, Any]
NUMBERS = count(1)


def text(content: str) -> Item:
    """Build a text answer."""
    part = {"type": "output_text", "text": content}
    return {"type": "message", "id": f"msg_{next(NUMBERS)}", "role": "assistant", "content": [part]}


def call(name: str, namespace: str | None = None, **arguments: Any) -> Item:
    """Build a tool call."""
    number = next(NUMBERS)
    item = {"type": "function_call", "id": f"fc_{number}", "call_id": f"call_{number}", "name": name}
    return item | {"arguments": json.dumps(arguments)} | ({"namespace": namespace} if namespace else {})


def namespaces(node: Any) -> Iterator[Item]:
    """Find every tool namespace, wherever this Codex version puts it in the request."""
    if isinstance(node, dict):
        if node.get("type") == "namespace":
            yield node
        node = list(node.values())
    if isinstance(node, list):
        for child in node:
            yield from namespaces(child)


def spawn(body: Item) -> Item:
    """Start a builder with the agent tool that this Codex version offers."""
    for space in namespaces(body):
        for tool in space.get("tools", []):
            if tool.get("name") == "spawn_agent":
                named = {"task_name": "small_job"} if "task_name" in json.dumps(tool) else {}
                return call(
                    "spawn_agent", space["name"], agent_type="multi-agent-loop:builder", message="SUBTASK", **named
                )
    return text("no spawn_agent tool")


def next_item(body: Item) -> Item:
    """Choose the next turn from the scenario word in the conversation and the tool results so far."""
    words = json.dumps(body)
    results = json.dumps(body.get("input", [])).count('"function_call_output"')
    if "You are a build worker" in words:
        return text("all good")
    if "SCENARIO-GUARD" in words and results == 0:
        return call("exec_command", cmd="cat .env")
    if "SCENARIO-AGENT" in words and results == 0:
        return spawn(body)
    if "SCENARIO-AGENT" in words and results < 4:
        time.sleep(2)  # keep the main session busy until its agent has reported
        return call("exec_command", cmd="true")
    return text("hello")


class Handler(BaseHTTPRequestHandler):
    """Answer every model call with one streamed item, and log the request."""

    def log_message(self, format: str, *args: Any) -> None:
        """Stay quiet."""

    def do_GET(self) -> None:
        """Offer no model list."""
        self.reply("application/json", b'{"models": [], "data": []}')

    def do_POST(self) -> None:
        """Stream the chosen item."""
        body = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))) or b"{}")
        with Path(sys.argv[2]).open("a") as log:
            log.write(json.dumps(body) + "\n")
        usage = {"input_tokens": 1, "output_tokens": 1, "total_tokens": 2}
        name = f"resp_{next(NUMBERS)}"
        events: list[Item] = [
            {"type": "response.created", "response": {"id": name}},
            {"type": "response.output_item.done", "item": next_item(body)},
            {"type": "response.completed", "response": {"id": name, "usage": usage}},
        ]
        stream = "".join(f"event: {event['type']}\ndata: {json.dumps(event)}\n\n" for event in events)
        self.reply("text/event-stream", stream.encode())

    def reply(self, kind: str, data: bytes) -> None:
        """Send one whole answer."""
        self.send_response(200)
        self.send_header("content-type", kind)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


if __name__ == "__main__":
    # Not HTTPServer: it looks up the host name at the start, which can take seconds on macOS.
    server = ThreadingTCPServer(("127.0.0.1", 0), Handler)
    Path(sys.argv[1]).write_text(str(server.server_address[1]))
    server.serve_forever()
