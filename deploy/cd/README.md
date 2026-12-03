# SplitMate continuous deployment runbook

The public application repository runs CI. A private deployment repository
runs [SplitMate CD](deploy.yml) against the Swarm manager. This directory
contains a sanitized copy with repository and registry settings derived from
GitHub Actions configuration. It has no credentials or infrastructure addresses.

## How a release works

1. **Discover** runs every 15 minutes when GitHub schedules the workflow. It
   checks the current public `main` SHA for a successful push run of
   [CI](../../.github/workflows/ci.yml) and skips an already verified release.
2. **Publish** checks out that SHA on a GitHub-hosted runner. It builds the API
   and Caddy images, tags them with the source SHA, and publishes them to
   GHCR. The deployment uses the resulting image digests.
3. **Deploy** rechecks the public `main` SHA before using the release. On the
   Swarm manager it runs Alembic with the new API image, rolls out the API and
   Caddy, and checks tasks, image digests, migration completion and HTTP
   health. It records success in GitHub Deployments after verification.

## Set up a private deployment repository

1. Bootstrap the stack using the [infrastructure runbook](../../docs/infrastructure.md).
   The workflow updates the existing `splitmate` services. Register a dedicated
   Linux runner on the Swarm manager with the `splitmate-manager` label and
   access to Docker, Bash, curl, jq and GNU `timeout`.
2. Copy [deploy.yml](deploy.yml) to `.github/workflows/deploy.yml` in the
   private repository and copy this directory's [scripts](scripts/) into
   its root `scripts/` directory. Commit them to the private repository's
   `main` branch.
3. Configure the Actions variables and secret below.

| Setting | Kind | Value |
|---|---|---|
| `SOURCE_REPOSITORY` | Variable | The public application repository as `owner/repository`. Its default release branch is `main`. |
| `VERIFY_BASE_URL` | Variable | Base URL reachable from the Swarm manager, with no credentials or path. Defaults to `http://127.0.0.1`. Set the HTTPS origin if Caddy redirects HTTP. |
| `SWARM_GHCR_USERNAME` | Variable | Account allowed to read the GHCR packages, if private. |
| `SWARM_GHCR_READ_TOKEN` | Secret | Persistent GHCR package-read credential, required for private packages. Restarted tasks can pull the release using this credential. |

The publish job uses its own `GITHUB_TOKEN` with package-write permission.
The names of the GHCR packages follow the private repository name with
`-api` and `-caddy` suffixes. The workflow builds `linux/amd64` images for the
production Droplets. For a different fleet, update the platform in
[publish.sh](scripts/publish.sh).

## Trigger or verify CD

In the private repository, open **Actions → SplitMate CD → Run workflow**.
Select `main`. Leave `verify_only` checked to inspect the existing release,
or uncheck it to run release discovery and deploy an eligible new commit.
Collaborators need Write access to trigger the workflow.

```bash
gh workflow run deploy.yml --repo OWNER/PRIVATE-DEPLOY-REPO \
  --ref main -f verify_only=true
```

You can also run the checks directly from a Swarm manager with a copy of this
directory. Supply the base URL if Caddy serves a different origin.

```bash
./deploy/cd/scripts/verify-rollout.sh
docker node ls
docker service ps splitmate_db --filter desired-state=running
docker service inspect splitmate_db \
  --format '{{json .Spec.TaskTemplate.ContainerSpec.Mounts}}'
```

Expect API `2/2`, Caddy `1/1`, PostgreSQL `1/1` and the one-shot migration
task completed with exit code `0`. Check that PostgreSQL is on the labeled
database worker and that its data directory is backed by the attached
DigitalOcean volume.

From outside the Swarm, set `LIVE_URL` to the
[live URL in the application README](../../README.md#deployment-information).

```bash
curl --fail --silent --show-error --output /dev/null \
  --write-out 'Frontend HTTP %{http_code}\n' "${LIVE_URL%/}/"
curl --fail --silent --show-error "${LIVE_URL%/}/api/health" | jq .
```

The frontend should return HTTP 200. The health response contains
`"status":"ok"` and the serving API replica's name.

## Verify PostgreSQL persistence

Use an isolated test Swarm and a disposable volume. Follow the
[local Swarm setup](../../docs/monitoring.md#local-deployment), then run
`python scripts/seed_demo.py` from the application checkout. Sign in with a
generated demo account and note its group, an expense and the balances.

```bash
docker service ps --no-trunc splitmate_db
docker service update --force --detach=false splitmate_db
docker service ps --no-trunc splitmate_db
```

Confirm that the new task ID differs and PostgreSQL returns to `1/1`. Sign
in again with the original demo account and confirm that the same group,
expense and balances are still present.

On December 3, 2026, the test Swarm replaced a PostgreSQL task and the
original account and group were still accessible through the API. Killing
one test API task left the other serving requests, and Swarm restored
`2/2` replicas. The production check confirmed three ready nodes, both API
replicas healthy over the Swarm network, the volume attached to the database
worker, and HTTP 200 responses from the public homepage and health endpoint.

## Diagnose a failed release

- If **discover** skips the release, check the public push CI run for the
  current `main` SHA and the deployment history in the private repository.
- If **publish** fails, check GHCR package access and the target architecture.
- If **deploy** fails at migration, inspect `docker service logs splitmate_migrate`
  and check the database task before retrying. Alembic runs before the API and
  Caddy updates, so Swarm's service rollback leaves any schema changes in place.
- If a service update fails, inspect the stack tasks and service logs. Use the
  [infrastructure runbook](../../docs/infrastructure.md#deploy) to redeploy
  a previously verified digest once its schema compatibility is confirmed.
