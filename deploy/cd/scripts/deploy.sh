#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/common.sh"

[[ "${SOURCE_SHA:?}" =~ ^[0-9a-f]{40}$ ]]
digest_pattern='^sha256:[0-9a-f]{64}$'
[[ "${API_IMAGE:?}" == "$api_repository@"* && "${API_IMAGE#*@}" =~ $digest_pattern ]]
[[ "${CADDY_IMAGE:?}" == "$caddy_repository@"* && "${CADDY_IMAGE#*@}" =~ $digest_pattern ]]

current_sha=$(main_sha)
if [[ "$current_sha" != "$SOURCE_SHA" ]]; then
  printf 'Public main advanced during the build. The next discovery will check the new head.\n'
  exit 0
fi

bash "$(dirname "$0")/check-swarm.sh"
export DOCKER_CONFIG
DOCKER_CONFIG=$(mktemp -d)
trap 'rm -rf -- "$DOCKER_CONFIG"' EXIT

if [[ -n "${SWARM_GHCR_READ_TOKEN:-}" ]]; then
  printf '%s' "$SWARM_GHCR_READ_TOKEN" |
    docker login ghcr.io --username "${SWARM_GHCR_USERNAME:?Set the package-reader username}" --password-stdin
fi
for image in "$API_IMAGE" "$CADDY_IMAGE"; do
  if ! docker manifest inspect "$image" >/dev/null; then
    printf '%s\n' 'Cannot read the released image. Grant a persistent GHCR reader access or use publicly readable packages.' >&2
    exit 1
  fi
done

current_image() {
  docker service inspect "$1" --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}'
}

migration_status() {
  local task
  task=$(docker service ps --quiet --no-trunc splitmate_migrate | sed -n '1p')
  if [[ -n "$task" ]]; then
    docker inspect --type task "$task" | jq -r --arg image "$API_IMAGE" '
      .[0] | select(.Spec.ContainerSpec.Image == $image) |
      "\(.Status.State):\(.Status.ContainerStatus.ExitCode // -1)"'
  fi
}

if [[ "$(current_image splitmate_migrate)" != "$API_IMAGE" ]]; then
  docker service update --detach --with-registry-auth --image "$API_IMAGE" splitmate_migrate
else
  state=$(migration_status)
  case "$state" in
    failed:*|rejected:*|complete:[!0]*)
      docker service update --detach --force --with-registry-auth --image "$API_IMAGE" splitmate_migrate
      ;;
  esac
fi

state=
for attempt in {1..60}; do
  state=$(migration_status)
  case "$state" in
    complete:0) break ;;
    failed:*|rejected:*|complete:*)
      printf 'Migration failed (%s).\n' "$state" >&2
      exit 1
      ;;
  esac
  sleep 5
done
[[ "$state" == complete:0 ]] || { printf 'Migration timed out.\n' >&2; exit 1; }

roll_out() {
  local service=$1 image=$2 expected=$3 replicas status
  if [[ "$(current_image "$service")" != "$image" ]]; then
    timeout 300 docker service update --detach=false --with-registry-auth \
      --update-failure-action rollback --image "$image" "$service"
  fi
  [[ "$(current_image "$service")" == "$image" ]]
  for attempt in {1..20}; do
    replicas=$(docker service ls --filter "name=$service" --format '{{.Name}} {{.Replicas}}' |
      awk -v name="$service" '$1 == name { print $2 }')
    status=$(docker service inspect "$service" --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}')
    case "$status" in
      paused|rollback_started|rollback_paused|rollback_completed)
        printf '%s stopped updating (%s).\n' "$service" "$status" >&2
        return 1
        ;;
    esac
    if [[ "$replicas" == "$expected" && ( -z "$status" || "$status" == completed ) ]]; then
      return 0
    fi
    sleep 3
  done
  return 1
}

roll_out splitmate_api "$API_IMAGE" 2/2
roll_out splitmate_caddy "$CADDY_IMAGE" 1/1
bash "$(dirname "$0")/verify-rollout.sh"

record=$(jq -nc --arg ref "${GITHUB_SHA:?}" --arg sha "$SOURCE_SHA" \
  --arg api "$API_IMAGE" --arg caddy "$CADDY_IMAGE" '
  {ref: $ref, environment: "splitmate-production", auto_merge: false, required_contexts: [],
   payload: {source_sha: $sha, api_image: $api, caddy_image: $caddy}}')
record_id=$(deploy_api_request --request POST --data "$record" "$deploy_api/deployments" |
  jq -er '.id | numbers')
deploy_api_request --request POST --data '{"state":"success","auto_inactive":true}' \
  "$deploy_api/deployments/$record_id/statuses" >/dev/null
printf 'Deployed and verified public main %s.\n' "$SOURCE_SHA"
