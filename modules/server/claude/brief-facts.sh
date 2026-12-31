# What the morning brief starts from: a clean copy of the vault as it is on GitHub, and
# what was committed lately, since the job itself has no way to run git.
vault=$HOME/projects/vault
copy=$HOME/.cache/brief-vault
date '+It is %A %d %B %Y, %H:%M, Europe/London.'
git -C "$vault" fetch -q origin main 2>/dev/null || echo "GitHub did not answer, so the vault may be behind: say so."
[ -d "$copy/.git" ] || git clone -q --no-checkout "$vault" "$copy"
git -C "$copy" fetch -q origin refs/remotes/origin/main
git -C "$copy" checkout -qf --detach FETCH_HEAD
echo "The vault is as it was at its last commit, $(git -C "$copy" log -1 --format='%ad' --date=format:'%d/%m/%Y %H:%M')."
for repo in "$HOME"/projects/*/; do
  [ -d "$repo/.git" ] || continue
  name=$(basename "$repo")
  [ "$name" = vault ] || git -C "$repo" fetch -q origin 2>/dev/null || echo "$name: GitHub did not answer."
  lately=$(git -C "$repo" log --remotes --branches --since='36 hours ago' --date=format:'%d/%m %H:%M' --format='%ad %s' | head -60)
  [ -z "$lately" ] || printf '\nCommits to %s in the last 36 hours:\n%s\n' "$name" "$lately"
done
