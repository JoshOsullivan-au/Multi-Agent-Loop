"""A stand-in for the Messages API that plays fixed turns, so the real CLI runs the real hooks."""

import json
import sys
from http.server import BaseHTTPRequestHandler
from pathlib import Path
from socketserver import ThreadingTCPServer
from typing import Any

Block = dict[str, Any]


def tool(name: str, **tool_input: Any) -> Block:
    """Build a tool call."""
    return {"type": "tool_use", "id": f"toolu_{name}", "name": name, "input": tool_input}


def text(content: str) -> Block:
    """Build a text answer."""
    return {"type": "text", "text": content}


def next_block(body: dict[str, Any]) -> Block:
    """Choose the next turn from the scenario word in the conversation and the tool results so far."""
    words = json.dumps(body["messages"])
    results = words.count('"type": "tool_result"')
    if "SUBTASK" in words and "SCENARIO" not in words:
        return text("all good")
    if "SCENARIO-GUARD" in words and results == 0:
        return tool("Bash", command="cat .env", description="Show a file")
    if "SCENARIO-AGENT" in words and results == 0:
        return tool(
            "Agent",
            description="Small job",
            prompt="SUBTASK",
            subagent_type="multi-agent-loop:builder",
            run_in_background=False,
        )
    if "SCENARIO-TASK" in words and results == 0:
        return tool("TaskCreate", subject="Write parser", description="x")
    if "SCENARIO-TASK" in words and results == 1:
        return tool("TaskUpdate", taskId="1", status="completed")
    return text("hello")


class Handler(BaseHTTPRequestHandler):
    """Answer every model call with one streamed block."""

    def log_message(self, format: str, *args: Any) -> None:
        """Stay quiet."""

    def do_POST(self) -> None:
        """Stream the chosen block."""
        body = json.loads(self.rfile.read(int(self.headers.get("content-length", 0))) or b"{}")
        if "count_tokens" in self.path or "messages" not in body:
            self.reply("application/json", b'{"input_tokens": 1}')
            return
        block = next_block(body)
        usage = {"input_tokens": 1, "output_tokens": 1}
        message = {"id": "msg_1", "type": "message", "role": "assistant", "model": body["model"], "content": []}
        stop = "tool_use" if block["type"] == "tool_use" else "end_turn"
        if not body.get("stream"):
            whole = message | {"content": [block], "stop_reason": stop, "stop_sequence": None, "usage": usage}
            self.reply("application/json", json.dumps(whole).encode())
            return
        if block["type"] == "tool_use":
            start: Block = block | {"input": {}}
            delta = {"type": "input_json_delta", "partial_json": json.dumps(block["input"])}
        else:
            start, delta = text(""), {"type": "text_delta", "text": block["text"]}
        events: list[dict[str, Any]] = [
            {
                "type": "message_start",
                "message": message | {"stop_reason": None, "stop_sequence": None, "usage": usage},
            },
            {"type": "content_block_start", "index": 0, "content_block": start},
            {"type": "content_block_delta", "index": 0, "delta": delta},
            {"type": "content_block_stop", "index": 0},
            {"type": "message_delta", "delta": {"stop_reason": stop, "stop_sequence": None}, "usage": usage},
            {"type": "message_stop"},
        ]
        self.reply(
            "text/event-stream", "".join(f"event: {e['type']}\ndata: {json.dumps(e)}\n\n" for e in events).encode()
        )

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
