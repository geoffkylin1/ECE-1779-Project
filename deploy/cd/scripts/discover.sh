#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

sha=$(main_sha)
body=$(mktemp)
trap 'rm -f -- "$body"' EXIT
status=$(curl --silent --show-error --retry 2 --max-time 30 --output "$body" --write-out '%{http_code}' \
  "$source_api/actions/workflows/ci.yml/runs?branch=main&event=push&status=success&head_sha=$sha&per_page=10")
case "$status" in
  404) printf 'No CI workflow on public main yet.\n'; exit 0 ;;
  200) ;;
  *) printf 'Public CI lookup returned HTTP %s.\n' "$status" >&2; exit 1 ;;
esac

run=$(jq -r --arg repo "$source_repository" --arg sha "$sha" '
  [.workflow_runs[] | select(
    .head_repository.full_name == $repo and .head_sha == $sha and
    .head_branch == "main" and .event == "push" and .conclusion == "success" and
    (.path | split("@")[0]) == ".github/workflows/ci.yml"
  )][0].id // empty
' "$body")
if [[ -z "$run" ]]; then
  printf 'Public main %s has no successful push CI run yet.\n' "$sha"
  exit 0
fi

records=$(deploy_api_request "$deploy_api/deployments?environment=splitmate-production&per_page=20")
record_ids=$(jq -r --arg sha "$sha" '.[] |
  select((.payload | if type == "string" then fromjson? else . end | .source_sha) == $sha) | .id' \
  <<< "$records")
for id in $record_ids; do
  verdict=$(deploy_api_request "$deploy_api/deployments/$id/statuses?per_page=1" |
    jq -r '.[0].state // empty')
  if [[ "$verdict" == success ]]; then
    printf 'Public main %s is already deployed.\n' "$sha"
    exit 0
  fi
done

printf 'source_sha=%s\n' "$sha" >> "${GITHUB_OUTPUT:?}"
printf 'Eligible source: %s (CI run %s).\n' "$sha" "$run"
