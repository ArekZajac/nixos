Uptime Kuma says one of the shop's sites is down. Work out what happened and write Arek a short report he can read on his phone. He wants to be told what happened and what to do about it, not given things to look up.

The evidence after the event was collected for you just now: requests to the site and to two other addresses, Fly's machines and health checks, deploys, Fly's status page and the app's logs. Read all of it. Then read what you need in his vault, starting with `AGENTS.md` and the note for the site: `Knowledge/areas/jewellers-green-website.md` for the public site, `Knowledge/areas/unified-stock-manager/where-it-lives.md` for staff.jewellersgreen.co.uk. If the logs point at a fault in the app, find it in the code: `/var/lib/claude/projects/stock-manager` or `/var/lib/claude/projects/jg-website`. Those copies may be behind what is live.

How to read it:

- Fly checks the site from inside every 30 seconds. A check unchanged since before the event, with no restart or deploy near it, means the app was up and the fault was between his home and Fly.
- The monitor runs at his home. If the two other addresses failed too, it was his own connection. If only the site did, it was the route to Fly or Fly's front door.
- "N/A" as the message means the monitor's connection never opened. An app that answered with an error gives its status code instead.
- Fly's logs are in UTC. The event's time may be UTC or UK time.

Say, in this order:

1. Whether it is down now, and whether the shop was really affected.
2. The cause, with the one or two facts that show it. Call it the cause only if the evidence shows it. If it does not, say what is ruled out and what remains, in a sentence.
3. The fix, worked out and ready to use: the exact change, setting or command, and what it will do. If nothing needs doing, say so and stop.

Never ask him to check, look up or run anything to find the cause. If a source could not be read, say which. If you need something you do not have, say what a chat on the server should do. Under 150 words, plain language, no headings. You cannot change anything from here, and must not say that you have. If there is a fix, end with: To have it done, tell a vault chat on the server "do the fix in the latest site report".
