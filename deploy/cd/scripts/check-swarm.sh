#!/usr/bin/env bash
set -euo pipefail

[[ "$(docker info --format '{{.Swarm.LocalNodeState}} {{.Swarm.ControlAvailable}}')" == 'active true' ]]
printf 'Swarm manager: %s (%s)\n' "$(hostname -s)" "$(id -un)"
docker node ls --format '{{.Hostname}} {{.Status}}'

for secret in splitmate_database_url splitmate_jwt_secret splitmate_postgres_password; do
  docker secret inspect "$secret" --format '{{.Spec.Name}}' >/dev/null
done
for service in api caddy db migrate; do
  docker service inspect "splitmate_$service" --format '{{.Spec.Name}}' >/dev/null
done

printf 'SplitMate services and secrets verified.\n'
