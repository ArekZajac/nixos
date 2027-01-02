"""What each open chat is doing right now, for the dots in his Mac's menu bar.

GET / answers a list of the chats that are not idle, oldest first. Claude Code keeps a
file per running chat that says busy, waiting, idle or shell, which is idle with a
command still running in the background. What a busy
one is doing comes from the end of its transcript. Only reads, and only on 127.0.0.1;
tailscale.nix shares it on the tailnet.
"""
import json
import os
import re
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

CLAUDE = Path(os.environ.get("CLAUDE_CONFIG_DIR", Path.home() / ".claude"))
TAIL = 2_000_000        # bytes of transcript looked at; one tool result can be large

READS = {"Read", "Grep", "Glob", "LS", "ToolSearch", "ListMcpResourcesTool", "ReadMcpResourceTool"}
EDITS = {"Edit", "Write", "MultiEdit", "NotebookEdit"}
AGENTS = {"Agent", "Task"}
ASKS = {"AskUserQuestion", "ExitPlanMode"}
# Most reading is done through Bash, so a command that starts with one of these is reading.
LOOKS = re.compile(r"(?:cd\s+\S+\s*(?:&&|;|\n)\s*)?(?:cat|ls|head|tail|grep|rg|find|fd|tree|wc|stat|file|jq|sed -n"
                   r"|git (?:-C \S+ )?(?:status|log|diff|show|fetch))\b")

ENDED = re.compile(r"<task-id>([\w-]+)</task-id>")

cache = {}              # transcript path -> (size, activity, prompt)


def kind(name, given):
    if name in ASKS:
        return "waiting"
    if name in EDITS:
        return "editing"
    if name in AGENTS:
        return "agents"
    if name in READS:
        return "reading"
    if name == "Bash":
        return "reading" if LOOKS.match(str(given.get("command", "")).strip()) else "running"
    if name.startswith("Web") or "browser" in name.lower():
        return "web"
    return "running"


def activity(path):
    """The tool still without a result, else agents it has stopped to wait for, else
    thinking; and the start of his last message."""
    size = path.stat().st_size
    if path in cache and cache[path][0] == size:
        return cache[path][1:]
    with path.open("rb") as f:
        f.seek(max(0, size - TAIL))
        lines = f.read().split(b"\n")
    if size > TAIL:
        lines = lines[1:]
    open_tools, agents, stopped, prompt = {}, set(), False, None
    for line in lines:
        try:
            entry = json.loads(line)
        except ValueError:
            continue        # the line being written
        if entry.get("type") == "last-prompt":
            prompt = entry.get("lastPrompt") or prompt
        if b"<task-notification>" in line:
            agents -= set(ENDED.findall(line.decode(errors="replace")))
        result = entry.get("toolUseResult")
        if isinstance(result, dict):
            if result.get("status") == "async_launched":
                agents.add(result.get("agentId"))
            agents.discard(result.get("task_id"))       # stopped by hand
        if entry.get("isSidechain") or entry.get("type") not in ("assistant", "user"):
            continue
        message = entry.get("message") or {}
        stopped = entry["type"] == "assistant" and message.get("stop_reason") == "end_turn"
        content = message.get("content")
        if not isinstance(content, list):
            content = []
        results = [b for b in content if b.get("type") == "tool_result"]
        if entry["type"] == "user" and not results:
            open_tools.clear()      # a new message: whatever was open was interrupted
        for b in results:
            open_tools.pop(b.get("tool_use_id"), None)
        for b in content:
            if b.get("type") == "tool_use":
                open_tools[b["id"]] = kind(b["name"], b.get("input") or {})
    now = "agents" if agents and stopped else "thinking"
    if open_tools:
        now = "waiting" if "waiting" in open_tools.values() else list(open_tools.values())[-1]
    prompt = prompt or (cache.get(path) or (0, 0, None))[2]
    cache[path] = (size, now, prompt)
    return now, prompt


def alive(chat):
    """Is that process still the one that wrote the file?"""
    try:
        stat = Path(f"/proc/{int(chat['pid'])}/stat").read_text()
    except (OSError, ValueError, KeyError):
        return False
    return chat.get("procStart") in (None, stat.rpartition(")")[2].split()[19])


def chats():
    found = []
    for file in (CLAUDE / "sessions").glob("*.json"):
        try:
            chat = json.loads(file.read_text())
            if chat.get("status") not in ("busy", "waiting", "shell") or not alive(chat):
                continue
            sid = chat["sessionId"]
            doing, prompt = "thinking", None
            paths = list((CLAUDE / "projects").glob(f"*/{sid}.jsonl"))
            if paths:
                doing, prompt = activity(max(paths, key=lambda p: p.stat().st_mtime))
            if chat["status"] != "busy":
                doing = {"waiting": "waiting", "shell": "background"}[chat["status"]]
            found.append({
                "id": sid,
                "doing": doing,
                "about": " ".join((prompt or "").split())[:80],
                "since": chat.get("promptedAt") or chat.get("statusUpdatedAt"),
                "started": chat.get("startedAt") or 0,
                "url": f"https://claude.ai/code/{chat['bridgeSessionId']}" if chat.get("bridgeSessionId") else None,
            })
        except (OSError, ValueError, KeyError):
            continue        # a file half written, or a chat that has just closed
    return sorted(found, key=lambda c: (c["started"], c["id"]))


class Handler(BaseHTTPRequestHandler):
    def do_GET(self):
        body = json.dumps(chats()).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    ThreadingHTTPServer(("127.0.0.1", int(sys.argv[1]) if len(sys.argv) > 1 else 3180), Handler).serve_forever()
