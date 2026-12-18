#!/usr/bin/env bash
# Renders a terminal-style SVG of recent activity into $1 (default: dist).
set -euo pipefail

user="owenrumney"
feed="https://www.owenrumney.co.uk/feed.xml"
out="${1:-dist}"
mkdir -p "$out"

# My pushes and merged PRs, grouped into the 3 latest repos; squash merges only show up as PR events.
items="[]"
while read -r event; do
  repo=$(jq -r .repo <<<"$event")
  if [[ $(jq -r .type <<<"$event") == "PushEvent" ]]; then
    found=$(gh api "repos/$repo/commits/$(jq -r .sha <<<"$event")" --jq '{login: (.author.login // ""), msg: (.commit.message | split("\n")[0])}' 2>/dev/null || echo '{}')
  else
    found=$(gh api "repos/$repo/pulls/$(jq -r .pr <<<"$event")" --jq '{login: .user.login, msg: .title}' 2>/dev/null || echo '{}')
  fi
  if [[ $(jq -r '.login // ""' <<<"$found") == "$user" ]]; then
    items=$(jq -c --argjson e "$event" --arg msg "$(jq -r .msg <<<"$found")" '. + [{repo: $e.repo, type: $e.type, at: $e.at, msg: $msg}]' <<<"$items")
  fi
done < <(gh api "users/$user/events/public?per_page=100" --jq "
  [.[] | select(.repo.name != \"$user/$user\")
       | select(.type == \"PushEvent\" or (.type == \"PullRequestEvent\" and .payload.action == \"merged\"))][:30][]
  | {type, repo: .repo.name, sha: .payload.head, pr: .payload.number, at: .created_at} | tojson")

# The feed drops events, so counts come from each repo's default branch over 7 days.
since=$(jq -rn 'now - 7 * 86400 | todate')
now="[]"
while read -r latest; do
  repo=$(jq -r .repo <<<"$latest")
  count=$(gh api "repos/$repo/commits?author=$user&since=$since&per_page=100" --jq length 2>/dev/null || echo 0)
  [[ "$count" -gt 0 ]] || continue
  now=$(jq -c --argjson l "$latest" --argjson n "$count" '. + [$l + {commits: $n}]' <<<"$now")
  [[ $(jq length <<<"$now") -ge 3 ]] && break
done < <(jq -c '
  (reduce .[].repo as $r ([]; if any(.[]; . == $r) then . else . + [$r] end))[] as $r
  | first(.[] | select(.repo == $r)) | {repo, msg, at}' <<<"$items")

shipped=$(gh api graphql -f query="{user(login:\"$user\"){repositories(first:100,ownerAffiliations:OWNER,privacy:PUBLIC,isFork:false,orderBy:{field:PUSHED_AT,direction:DESC}){nodes{name latestRelease{tagName publishedAt}}}}}" \
  --jq '[.data.user.repositories.nodes[] | select(.latestRelease) | {name, tag: .latestRelease.tagName, at: .latestRelease.publishedAt}] | sort_by(.at) | reverse | .[:5]')

top=$(gh api graphql -f query="{tfsec:repository(owner:\"aquasecurity\",name:\"tfsec\"){nameWithOwner stargazerCount description} user(login:\"$user\"){repositories(first:10,ownerAffiliations:OWNER,privacy:PUBLIC,isFork:false,isArchived:false,orderBy:{field:STARGAZERS,direction:DESC}){nodes{nameWithOwner stargazerCount description}}}}" \
  --jq '[.data.tfsec] + .data.user.repositories.nodes[:4] | map({name: (.nameWithOwner | ltrimstr("'"$user"'/")), stars: .stargazerCount, desc: (.description // "")}) | .[0].desc = "Terraform scanner I co-created, now inside Trivy"')

# Private work only exists as one combined count (needs "include private contributions" on).
week=$(gh api graphql -f query="{user(login:\"$user\"){contributionsCollection(from:\"$since\"){totalCommitContributions totalPullRequestContributions restrictedContributionsCount contributionCalendar{totalContributions}}}}" \
  --jq '.data.user.contributionsCollection | {total: .contributionCalendar.totalContributions, commits: .totalCommitContributions, prs: .totalPullRequestContributions, private: .restrictedContributionsCount}')

xml=$(curl -fsSL "$feed" || true)
post_title=$(xmllint --xpath 'string(//*[local-name()="entry"][1]/*[local-name()="title"])' - <<<"$xml" 2>/dev/null || true)
post_at=$(xmllint --xpath 'string(//*[local-name()="entry"][1]/*[local-name()="published"])' - <<<"$xml" 2>/dev/null || true)

data=$(jq -n \
  --argjson now "$now" \
  --argjson shipped "$shipped" --argjson top "$top" --argjson week "$week" \
  --arg post_title "$post_title" --arg post_at "$post_at" \
  '{now: $now, week: $week, shipped: $shipped, top: $top, post: {title: $post_title, at: $post_at}}')

for theme in dark light; do
  jq -r --arg theme "$theme" -f "$(dirname "$0")/terminal.jq" <<<"$data" >"$out/terminal-$theme.svg"
done
