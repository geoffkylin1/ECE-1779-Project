#!/usr/bin/env bash
set -euo pipefail

base_url=${1:-${VERIFY_BASE_URL:-http://127.0.0.1}}
base_url=${base_url%/}

replicas=$(docker stack services splitmate --format '{{.Name}} {{.Replicas}}')
for expected in 'splitmate_api 2/2' 'splitmate_caddy 1/1' 'splitmate_db 1/1'; do
  if ! grep -Fxq "$expected" <<< "$replicas"; then
    printf 'Expected %s. Current services:\n%s\n' "$expected" "$replicas" >&2
    exit 1
  fi
done

verify_image() {
  local service=$1 desired_image=$2 expected=$3 image count update_state
  image=$(docker service inspect "$service" --format '{{.Spec.TaskTemplate.ContainerSpec.Image}}')
  if [[ -n "$desired_image" && "$image" != "$desired_image" ]]; then
    printf '%s is not using the requested image.\n' "$service" >&2
    return 1
  fi
  update_state=$(docker service inspect "$service" --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}')
  if [[ -n "$update_state" && "$update_state" != completed ]]; then
    printf '%s update state is %s.\n' "$service" "$update_state" >&2
    return 1
  fi
  count=$(docker service ps --no-trunc --filter desired-state=running \
    --format '{{.Image}} {{.CurrentState}}' "$service" |
    awk -v image="$image" '$1 == image && $2 == "Running" { count++ } END { print count+0 }')
  if [[ "$count" != "$expected" ]]; then
    printf '%s has %s running tasks on the expected image, wanted %s.\n' "$service" "$count" "$expected" >&2
    return 1
  fi
  printf '%s\n' "$image"
}

api_image=$(verify_image splitmate_api "${API_IMAGE:-}" 2)
verify_image splitmate_caddy "${CADDY_IMAGE:-}" 1 >/dev/null

migration_task=$(docker service ps --no-trunc --format '{{.ID}}' splitmate_migrate | sed -n '1p')
if [[ -z "$migration_task" ]]; then
  printf 'No migration task found.\n' >&2
  exit 1
fi
migration=$(docker inspect --type task "$migration_task" \
  --format '{{.Spec.ContainerSpec.Image}} {{.Status.State}} {{.Status.ContainerStatus.ExitCode}}')
if [[ "$migration" != "$api_image complete 0" ]]; then
  printf 'Migration did not complete successfully on the current API image.\n' >&2
  exit 1
fi

status=$(curl --fail --silent --show-error --retry 3 --retry-delay 2 --max-time 10 \
  --output /dev/null --write-out '%{http_code}' "$base_url/")
if [[ "$status" != 200 ]]; then
  printf 'Frontend returned HTTP %s, wanted 200.\n' "$status" >&2
  exit 1
fi
curl --fail --silent --show-error --retry 3 --retry-delay 2 --max-time 10 \
  "$base_url/api/health" |
  jq -e '.status == "ok" and (.replica | strings | length > 0)' >/dev/null

printf 'API 2/2, Caddy 1/1, PostgreSQL 1/1, migration complete, frontend and API healthy.\n'
