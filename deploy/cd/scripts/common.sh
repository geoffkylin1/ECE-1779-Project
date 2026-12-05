#!/usr/bin/env bash
set -euo pipefail

source_repository=${SOURCE_REPOSITORY:?Set the SOURCE_REPOSITORY Actions variable to owner/repository}
[[ "$source_repository" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]
readonly source_repository
readonly source_api="${GITHUB_API_URL:?}/repos/$source_repository"
readonly deploy_api="$GITHUB_API_URL/repos/${GITHUB_REPOSITORY:?}"
registry_repository=$(printf '%s' "$GITHUB_REPOSITORY" | tr '[:upper:]' '[:lower:]')
readonly api_repository="ghcr.io/$registry_repository-api"
readonly caddy_repository="ghcr.io/$registry_repository-caddy"

http_get() {
  curl --fail --silent --show-error --retry 2 --max-time 30 "$@"
}

main_sha() {
  http_get "$source_api/git/ref/heads/main" |
    jq -er '.object.sha | select(test("^[0-9a-f]{40}$"))'
}

deploy_api_request() {
  http_get --header "Authorization: Bearer ${DEPLOYMENT_TOKEN:?}" \
    --header 'Accept: application/vnd.github+json' \
    --header 'Content-Type: application/json' "$@"
}
