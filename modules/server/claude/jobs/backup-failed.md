A backup of the shop's stock manager is late or failed. Work out why and write Arek a short report he can read on his phone. He wants to be told what happened and what to do about it, not given things to look up.

The evidence after the event was collected for you just now: what the app's backup page says, the latest backup runs and database dumps, Fly's machines, deploys and the app's logs. Read all of it. Then read, in his vault, `AGENTS.md` and `Knowledge/areas/unified-stock-manager/where-it-lives.md`, and search `Knowledge/areas/unified-stock-manager/history.md` for "backup": it has failed before, and what fixed it is there. The code is in `/var/lib/claude/projects/stock-manager`, `src/backup.rs` first, and may be behind what is live.

There are two halves: the app dumps its database every night just after 02:00, and a Google script copies new files to Drive every hour and reports each run to the app. Fly's logs are in UTC.

Say, in this order:

1. What is not backed up, and since when.
2. The cause, with the one or two facts that show it. Call it the cause only if the evidence shows it. If it does not, say what is ruled out and what remains, in a sentence.
3. The fix, worked out and ready to use: the exact change, setting or command, and what it will do.

Never ask him to check, look up or run anything to find the cause. If a source could not be read, say which. If you need something you do not have, say what a chat on the server should do. Under 150 words, plain language, no headings. You cannot change anything from here, and must not say that you have. If there is a fix, end with: To have it done, tell a vault chat on the server "do the fix in the latest backup report".
