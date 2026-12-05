#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

[[ "${SOURCE_SHA:?}" =~ ^[0-9a-f]{40}$ ]]
[[ "$(git -C app rev-parse HEAD)" == "$SOURCE_SHA" ]]
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf -- "$DOCKER_CONFIG"' EXIT
printf '%s' "${REGISTRY_TOKEN:?}" |
  docker login ghcr.io --username "${GITHUB_ACTOR:?}" --password-stdin

publish() {
  local key=$1 image=$2 dockerfile=$3 digest
  if digest=$(docker buildx imagetools inspect "$image:sha-$SOURCE_SHA" \
    --format '{{json .Manifest}}' 2>/dev/null |
    jq -er '.digest | select(test("^sha256:[0-9a-f]{64}$"))'); then
    printf '%s=%s@%s\n' "$key" "$image" "$digest" >> "${GITHUB_OUTPUT:?}"
    printf 'Reusing existing image for source %s.\n' "$SOURCE_SHA"
    return
  fi
  docker buildx build --platform linux/amd64 --push \
    --file "$dockerfile" --tag "$image:sha-$SOURCE_SHA" \
    --label "org.opencontainers.image.source=https://github.com/${GITHUB_REPOSITORY:?}" \
    --label "org.opencontainers.image.url=https://github.com/$source_repository" \
    --label "org.opencontainers.image.revision=$SOURCE_SHA" \
    --metadata-file "$DOCKER_CONFIG/$key.json" app
  digest=$(jq -er '.["containerimage.digest"] | select(test("^sha256:[0-9a-f]{64}$"))' \
    "$DOCKER_CONFIG/$key.json")
  printf '%s=%s@%s\n' "$key" "$image" "$digest" >> "${GITHUB_OUTPUT:?}"
}

publish api_image "$api_repository" app/Dockerfile
publish caddy_image "$caddy_repository" app/deploy/caddy/Dockerfile
