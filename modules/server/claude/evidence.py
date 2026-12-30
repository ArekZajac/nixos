"""What can be found out about one of the shop's apps, for a job to read.

Printed as text by "claude-evidence <address>". Fixed commands that only look,
run before Claude starts, so that a job has the facts and Claude still has no way
to run anything. The Fly tokens are the ones connect-fly.sh saved.
"""
import base64
import json
import os
import re
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from urllib.parse import urlsplit

APPS = {
    "staff.jewellersgreen.co.uk": "jg-stock-manager",
    "jewellersgreen.co.uk": "jg-public-website",
    "www.jewellersgreen.co.uk": "jg-public-website",
}
PROBES = int(os.environ.get("EVIDENCE_PROBES", "7"))
GAP = 10                # seconds between probes
FLYCTL = os.environ.get("FLYCTL", "flyctl")
BACKUPS = """begin read only;
select 'run', at, ok, left(message, 200) from public.backup_runs order by at desc limit 8;
select 'dump', made_at from public.backups order by made_at desc limit 5; commit"""


def when(ms):
    return time.strftime("%Y-%m-%d %H:%M:%S UTC", time.gmtime(ms / 1000))


def get(url):
    """One request: what it answered, and how long that took."""
    start = time.monotonic()
    try:
        with urllib.request.urlopen(url, timeout=15) as r:
            said = f"{r.status} {r.read(300).decode(errors='replace').strip()!r}" if "/healthz" in url else str(r.status)
    except urllib.error.HTTPError as e:
        said = f"{e.code} {e.read(300).decode(errors='replace').strip()!r}"
    except (OSError, ValueError) as e:
        said = f"no answer: {getattr(e, 'reason', e)}"
    return f"{said} in {time.monotonic() - start:.2f}s"


def connect(host):
    start = time.monotonic()
    try:
        socket.create_connection((host, 443), timeout=10).close()
        return f"connected in {time.monotonic() - start:.2f}s"
    except OSError as e:
        return f"did not connect: {e}"


def fly(app, *args):
    token = Path.home() / ".config" / "fly" / app
    env = os.environ | {
        "FLY_API_TOKEN": token.read_text().strip(), "FLY_APP": app,
        "FLY_NO_UPDATE_CHECK": "1", "FLY_CONFIG_DIR": f"{os.environ.get('TMPDIR', '/tmp')}/flycfg",
    }
    Path(env["FLY_CONFIG_DIR"]).mkdir(exist_ok=True)
    done = subprocess.run([FLYCTL, *args], env=env, text=True, capture_output=True, timeout=60)
    if done.returncode:
        raise RuntimeError((done.stderr or done.stdout).strip()[-300:])
    return done.stdout


def section(title, work):
    print(f"\n## {title}")
    try:
        print(work())
    except Exception as e:  # one source failing must not lose the others
        print(f"Could not be read: {type(e).__name__}: {e}")


def main():
    parts = urlsplit(sys.argv[1] if len(sys.argv) > 1 else "")
    host = parts.hostname or ""
    if host not in APPS:
        print(f"No evidence is collected for {host or 'an event with no address'}.")
        return
    app = APPS[host]
    asked = f"https://{host}{'/healthz' if app == 'jg-stock-manager' else '/'}"
    machines = []

    def probes():
        # The other two say whether it is this house's connection that is at fault.
        lines = []
        for n in range(PROBES):
            if n:
                time.sleep(GAP)
            lines.append(f"{time.strftime('%H:%M:%S UTC', time.gmtime())}  site: {get(asked)}"
                         f" | 1.1.1.1: {connect('1.1.1.1')} | github.com: {connect('github.com')}")
        return "\n".join(lines)

    def status():
        machines.extend(json.loads(fly(app, "status", "--json"))["Machines"])
        lines = []
        for m in machines:
            group = (m.get("config", {}).get("metadata") or {}).get("fly_process_group", "app")
            lines.append(f"{group} {m['id']}: {m['state']}")
            for c in m.get("checks") or []:
                lines.append(f"  health check {c['status']}, unchanged since {c['updated_at']}" + (
                    f": {c['output'][:200]}" if c.get("output") and c["status"] != "passing" else ""))
            for e in (m.get("events") or [])[:6]:
                lines.append(f"  {when(e['timestamp'])}  {e['type']}, {e['status']}")
        return "\n".join(lines)

    def releases():
        found = json.loads(fly(app, "releases", "--json"))[:5]
        return "\n".join(f"v{r.get('Version')}  {r.get('Status')}  {r.get('CreatedAt')}" for r in found)

    def logs():
        text = re.sub(r"\x1b\[[0-9;]*m", "", fly(app, "logs", "--no-tail"))
        return "\n".join(line[:400] for line in text.splitlines()[-100:])

    def fly_status():
        with urllib.request.urlopen("https://status.flyio.net/api/v2/summary.json", timeout=15) as r:
            s = json.load(r)
        return "\n".join([s["status"]["description"]] + [
            f"{i['name']}: {i['status']}, since {i['created_at']}" for i in s.get("incidents", [])])

    def backups():
        worker = next(m["id"] for m in machines if m["state"] == "started"
                      and m["config"]["metadata"].get("fly_process_group") == "worker")
        sql = base64.b64encode(BACKUPS.encode()).decode()
        out = json.loads(fly(app, "machine", "exec", worker, "--json",
                             f"sh -c 'echo {sql} | base64 -d | /usr/lib/postgresql/17/bin/psql \"$DATABASE_URL\" -X -A -t -q'"))
        return (out.get("stdout") or "") + (out.get("stderr") or "")

    print(f"Collected {time.strftime('%Y-%m-%d %H:%M:%S UTC', time.gmtime())} from the server at his home, the same connection the monitor uses.")
    section(f"The site, asked {PROBES} times, with two other addresses beside it", probes)
    section("The front page", lambda: get(f"https://{host}/"))
    section(f"Fly's machines for {app}, from inside Fly", status)
    section("The latest deploys", releases)
    section("Fly's own status page", fly_status)
    if app == "jg-stock-manager":
        section("What /healthz/backup says", lambda: get(f"https://{host}/healthz/backup"))
        section("The latest backup runs and database dumps", backups)
    section("The app's last 100 log lines", logs)


main()
