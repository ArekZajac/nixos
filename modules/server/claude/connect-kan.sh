here=http://127.0.0.1:3002
site=https://server.taile21fb5.ts.net:3002
dir=$HOME/.config/kan

[ "$(id -un)" = claude ] || { echo "Run it as: sudo -iu claude claude-connect-kan"; exit 1; }
umask 077
mkdir -p "$dir"
if [ "${1:-}" = mac ]; then
  [ -s "$dir/key" ] || { echo "Run it without \"mac\" first."; exit 1; }
  echo "Paste this into a terminal on the Mac. It holds Claude's key, so keep it off anything shared."
  echo
  echo "claude mcp add --scope user --transport http kan $site/api/v1/mcp --header 'Authorization: Bearer $(cat "$dir/key")'"
  exit 0
fi
curl -fsS -m 10 "$here/api/health" >/dev/null || { echo "Kan is not answering. Try: systemctl status podman-kan"; exit 1; }

api() { # method, path, body
  curl -fsS -m 20 -X "$1" -H "Authorization: Bearer $(cat "$dir/key")" -H 'Content-Type: application/json' \
    ${3:+--data "$3"} "$here/api/v1$2"
}

if [ ! -s "$dir/key" ] || ! api GET /users/me >/dev/null 2>&1; then
  [ -s "$dir/password" ] || head -c 32 /dev/urandom | base64 -w0 | tr -cd 'A-Za-z0-9' > "$dir/password"
  account=$(jq -n --rawfile p "$dir/password" '{name: "Claude", email: "claude@server.local", password: $p}')
  sign() {
    curl -sS -m 20 -o /dev/null -D - -H 'Content-Type: application/json' -H "Origin: $site" \
      --data "$account" "$here/api/auth/$1/email" \
      | tr -d '\r' | sed -n 's/^[Ss]et-[Cc]ookie: \([^;]*\).*/\1/p' | paste -sd';'
  }
  # Sent back by hand: the cookie is for https, and this goes to the port directly.
  cookie=$(sign sign-in)
  [ -n "$cookie" ] || cookie=$(sign sign-up)
  [ -n "$cookie" ] || { echo "Kan would not make Claude's account."; exit 1; }
  curl -fsS -m 20 -H "Cookie: $cookie" -H "Origin: $site" -H 'Content-Type: application/json' \
    --data '{"name": "claude", "prefix": "kan_"}' "$here/api/auth/api-key/create" | jq -er .key > "$dir/key.new"
  mv "$dir/key.new" "$dir/key"
fi

space=$(api GET /workspaces | jq -r '[.. | objects | select(.name? == "Projects") | .publicId][0] // empty')
[ -n "$space" ] || space=$(api POST /workspaces '{"name": "Projects"}' | jq -er .publicId)

claude mcp remove --scope user kan >/dev/null 2>&1 || true
claude mcp add --scope user --transport http kan "$here/api/v1/mcp" --header "Authorization: Bearer $(cat "$dir/key")" >/dev/null
# The same again for the morning brief, which is not given the servers added above.
jq -n --rawfile k "$dir/key" --arg u "$here/api/v1/mcp" \
  '{mcpServers: {kan: {type: "http", url: $u, headers: {Authorization: ("Bearer " + ($k | rtrimstr("\n")))}}}}' > "$dir/mcp.json"
claude mcp get kan | sed -n '/Status/p'

echo "Open this on a device on the tailnet and make your own account:"
echo
echo "    $(api POST "/workspaces/$space/invites" | jq -er .inviteLink)"
echo
read -rp "Press Enter once you have joined. "
# An invite makes a member. He runs the place.
api GET "/workspaces/$space/members" | jq -r '.results[] | select(.role != "admin" and .status == "active") | .publicId' \
  | while read -r who; do
      api PATCH "/workspaces/$space/members/$who/role" '{"role": "admin"}' | jq -r '"\(.user.name // .email) is an admin now."'
    done
