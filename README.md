# SplitMate

## Team Information

TODO (all): name, student number, preferred email

| Name | Student number | Preferred email |
|---|---|---|
| Fanyi Luo | TODO | TODO |
| Ting Kan Wu | 1008474081 | tingkan.wu@mail.utoronto.ca |
| Zhiyuan Diao | 1002315014 | zhiyuan.diao@mail.utoronto.ca |
| Zhuoxin Liu | 1013922490 | zhuoxin.liu@mail.utoronto.ca |

## Motivation

Students and roommates share costs all the time: rent, utilities, groceries, transport and trips. These expenses usually end up in group chats, personal notes or spreadsheets. After a few weeks, people forget who paid, who took part in an expense, or whether a repayment was already made. Manual calculations add rounding errors, and the result is wrong balances and awkward disagreements.

Existing options only partly solve this. Chats and spreadsheets have no shared, trustworthy history and no access control. Splitwise covers the use case, but its free tier limits how many expenses can be added per day. SplitMate focuses on a smaller set of essential features: groups, exact equal splits, balances and settlements.

The project is also a natural cloud-computing problem. Shared financial data must survive container restarts and redeployments, requests must be served by replicated application containers, each group's data must stay private, and the team must be able to show that the deployed system behaves correctly. One practical application lets us exercise state management, orchestration, security and monitoring together.

## Objectives

1. **Complete user flow:** register, create or join a group with an invite code, record expenses, view balances, record settlements, and filter the history, in a responsive web app that works on phones and laptops.
2. **Exact money handling:** store amounts as PostgreSQL `NUMERIC(12,2)`, split in integer cents with a fixed rule for leftover cents, and derive balances from expenses and settlements instead of storing them.
3. **Persistent state:** keep all data in PostgreSQL on a persistent volume so it survives container replacement.
4. **Resilient service:** run stateless FastAPI replicas on Docker Swarm with health checks, automatic task replacement and rolling updates.
5. **Security:** hash passwords, authenticate with short-lived JWTs, check group membership on every group request, and keep secrets out of Git.
6. **Repeatable delivery:** run automated tests on every pull request with GitHub Actions and automate deployment.
7. **Verifiable behaviour:** back every technical claim with tests, monitoring dashboards or failure tests.

## Technical Stack

| Layer | Technologies and role |
|---|---|
| Frontend | React, TypeScript, React Router and Tailwind CSS. Vite builds the application, MSW supplies a mock API for standalone development, and Vitest runs frontend tests. |
| Backend | Python 3.12, FastAPI and Uvicorn serve the REST API. Pydantic validates requests, and authentication uses Argon2 password hashing and JWTs. |
| Database | PostgreSQL 16 stores application data. SQLAlchemy and Psycopg handle database access, and Alembic applies schema migrations. |
| Web server | Caddy serves the React build, resolves client-side routes, and proxies `/api/*` to FastAPI. |
| Infrastructure | Docker Compose runs the local stack. Docker Swarm runs on DigitalOcean Droplets, with a DigitalOcean Block Storage volume for PostgreSQL and Swarm secrets for credentials. |
| Verification and delivery | GitHub Actions runs pytest, frontend checks, image builds and stack validation. GitHub Container Registry (GHCR) hosts the release images. The local Swarm test stack uses Blackbox Exporter, Prometheus, Alertmanager and Grafana. |

## Features

### Application features

- **Accounts:** register, log in and log out. Passwords are hashed with argon2, and sessions use JWTs that expire after 60 minutes. When a session expires, the app returns the user to the login page and then back to where they were.
- **Groups:** creating a group generates an eight-character invite code with a one-click copy button. Members join by entering the code, which is case-insensitive. Users only ever see the groups they belong to.
- **Expenses:** each expense records the amount, payer, participants, category (rent, utilities, groceries, transport, dining, entertainment or other), date and an optional note. The payer does not have to be a participant.
- **Exact equal split with live preview:** amounts are split in integer cents, and leftover cents go to participants in ascending user ID order, so $100.00 split three ways is exactly $33.34, $33.33 and $33.33. The form previews every share before saving, and the backend computes the same result.
- **Balances:** each member is shown as "gets back", "owes" or "settled up". Balances are calculated from expenses and settlements rather than stored, and always sum to zero.
- **Settlements:** repayments are recorded between members. A "Settle up" button pre-fills the form with the debtor, the creditor and the amount.
- **History and filters:** separate Expenses and Settlements tabs, filtered by date range and category.
- **Responsive design:** the same interface works on phones and laptops.

### How the features meet the course requirements

| Requirement | How SplitMate meets it |
|---|---|
| Docker and Docker Compose | The frontend (Caddy serving the React build), the FastAPI backend and PostgreSQL each run in containers; `docker compose up --build` starts the full stack locally. |
| PostgreSQL and persistent storage | Money is stored as `NUMERIC(12,2)`, and the schema is managed with Alembic migrations that run once in a dedicated `migrate` service. In production, PostgreSQL 16 stores its data on a DigitalOcean Volume and is pinned to the node it is attached to. |
| Deployment on DigitalOcean | Deployed on a three-node DigitalOcean Docker Swarm cluster running two API replicas, Caddy and PostgreSQL, at http://159.203.60.153/. |
| Orchestration (Docker Swarm) | Two stateless API replicas with health checks every 10 seconds, automatic restart on failure, rolling updates with automatic rollback, and Docker secrets for the JWT key and database password. |
| Monitoring | In production, DigitalOcean monitoring tracks each node's CPU and load. In our Swarm test environment, Blackbox Exporter probes `/api/health` through Caddy every 5 seconds, Prometheus stores the results, Alertmanager fires on downtime (20 s) or slow responses (over 2 s), and Grafana shows a four-panel dashboard. |
| Advanced feature: Security | Hashed passwords, JWT authentication, a membership check on every group endpoint (401, then 404, then 403), automated cross-group access tests on both the frontend and the backend, Docker secrets, security headers, and Caddy configured to enable HTTPS automatically once a domain is attached (the current deployment serves HTTP on its public IP). |
| Advanced feature: CI/CD | GitHub Actions runs backend tests against PostgreSQL, frontend lint, tests and build, and container builds, and validates the Swarm stack files on every pull request and push. Deployment is automated by a three-stage CD pipeline (discover, publish, deploy): discover and deploy run on a self-hosted GitHub Actions runner on the Swarm manager, publish builds versioned images on a GitHub-hosted runner and pushes them to GHCR, and deploy updates each service with a rolling update and automatic rollback, then checks that the API is 2/2 and healthy. The live pipeline runs from a private repository so deployment secrets stay out of this public repo; a sanitized copy of the workflow and its runbook are in [`deploy/cd/`](deploy/cd/README.md). |

## User Guide

Open the live URL listed under [Deployment Information](#deployment-information) in any modern browser, on a laptop or a phone. To run SplitMate locally instead, see the [Development Guide](#development-guide).

### 1. Create an account and log in

1. Click **Create one** on the login page.
2. Enter a display name, your email, and a password of at least 8 characters, then confirm the password and click **Create account**.
3. After registering, you are logged in automatically and land on **My groups**.

Your session lasts 60 minutes. When it expires, log in again and SplitMate returns you to the page you were on.

<!-- SCREENSHOT: docs/images/user-login.png — login page -->

### 2. Create a group and invite members

1. On **My groups**, click **New group**, enter a name (for example, "Apartment 4B") and click **Create group**.
2. SplitMate shows an eight-character invite code. Click **Copy** and send it to your roommates.

<!-- SCREENSHOT: docs/images/user-create-group.png — new group with its invite code -->

### 3. Join a group

1. On **My groups**, enter the eight-character code in the **Join with code** card and click **Join group**. Upper or lower case both work.
2. SplitMate opens the group page. You only see the groups you belong to.

### 4. Add an expense

1. On the group page, click **+ Add expense**.
2. Enter the amount, choose who paid under **Paid by**, and tick the members who shared it under **Split between**. Everyone is ticked by default. Pick a category, check the date and add an optional note.
3. Before saving, check the **Split preview**: it shows each person's share to the cent and confirms that the shares add up to the total.
4. Click **Add expense**. Balances and the history update immediately.

<!-- SCREENSHOT: docs/images/user-add-expense.png — add-expense form with the split preview -->

### 5. Check balances

The **Balances** card lists every member:

- **gets back $X** (green): this member is owed money.
- **owes $X** (red): this member should pay others.
- **settled up** (grey): nothing is owed.

Your own row is highlighted, and all balances add up to zero.

<!-- SCREENSHOT: docs/images/user-balances.png — balances card -->

### 6. Record a repayment

1. Next to a member who owes money, click **Settle up**. The form fills in who pays, who receives, and the amount.
2. Adjust the amount or date if needed, then click **Record settlement**. The balances update immediately.

You can also open **+ Record settlement** and fill in the form yourself.

<!-- SCREENSHOT: docs/images/user-settle-up.png — settlement form pre-filled by Settle up -->

### 7. Review and filter the history

1. In the **History** card, switch between the **Expenses** and **Settlements** tabs.
2. Filter by **From date** and **To date** or by **Category**. Click **Clear filters** to see everything again.
3. Click **Shares** under an expense to see each person's share.

<!-- SCREENSHOT: docs/images/user-history.png — history with a category filter applied -->

### 8. Privacy

Group pages are private. If someone who is not a member opens a group's link, SplitMate shows "You are not a member of this group" and no group data.

<!-- SCREENSHOT: docs/images/user-access-denied.png — 403 page for a non-member -->
#### Continuous integration evidence

The pull request passed all required CI checks: backend tests, container build, and frontend checks.

![Successful continuous integration checks](docs/images/ci-suc#### Published GHCR images

The API and Caddy production images were published to GHCR with the same release tag, `2ec59c5`.

![Published API image in GHCR](docs/images/ghcr-api.webp)

![Published Caddy image in GHCR](docs/images/ghcr-caddy.webp)

#### Monitoring and recovery evidencecess.webp)

#### Continuous deployment evidence
## Development Guide

### Run the full stack locally

Install Docker Engine or Docker Desktop with Docker Compose v2. From the
repository root, create a local configuration on your first run.

```bash
cp .env.example .env
openssl rand -hex 32
```

Set `JWT_SECRET_KEY` in `.env` to the generated value and keep the file out of
Git. Compose supplies local PostgreSQL settings and runs Alembic in the
`migrate` service before starting the API.

```bash
docker compose up --build --detach
docker compose ps
curl --fail http://localhost:8080/api/health
```

Open <http://localhost:8080> to use SplitMate. The health endpoint returns
`"status":"ok"` and the name of the API replica that handled the request.

Use these commands to inspect logs or stop the stack.

```bash
docker compose logs --follow caddy api migrate db
docker compose down
```

Compose preserves the named PostgreSQL volume when it stops the stack.

### Run checks and develop individual components

Use Python 3.12 for backend checks. Test collection needs a database URL.
Selecting `not integration` skips the tests that connect to PostgreSQL.
For database-backed tests and a standalone API server, follow the
[backend setup guide](docs/backend.md#local-development).

```bash
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements.txt
DATABASE_URL=postgresql+psycopg://localhost/splitmate python -m pytest -m 'not integration'
```

For frontend checks, use Node.js 22.12 or newer.

```bash
cd frontend
npm ci
npm run lint
npm test
npm run build
```

Run `npm run dev` from `frontend/` for a Vite server on
<http://localhost:5173> with the mock API. See the
[frontend guide](frontend/README.md) to connect it to a running FastAPI server.

### Deployment and resilience testing

The [infrastructure runbook](docs/infrastructure.md) covers Swarm setup, node
labels, persistent storage, secrets and deployment. The
[monitoring and resilience runbook](docs/monitoring.md) covers the local Swarm
test stack, including replica recovery, PostgreSQL persistence and alerts.
Submit changes through a pull request for teammate review and keep production
secrets out of Git.

#### Monitoring and recovery evidence

**Healthy baseline:** Grafana reports the service as healthy, HTTP 200, and 100% availability.

![Grafana healthy baseline](docs/images/grafana-healthy.webp)

**Failure detected:** During the failure test, the probe reports DOWN and HTTP status 0, while response time exceeds three seconds.

![Grafana detecting service failure](docs/images/grafana-down.webp)

**Service recovered:** After recovery, the health check returns HTTP 200 again. The five-minute availability gauge still includes the earlier outage window.

![Grafana showing service recovery](docs/images/grafana-recovered.webp)

## Deployment Information

**Live URL** [http://159.203.60.153/](http://159.203.60.153/)

SplitMate runs in DigitalOcean's Toronto region (`tor1`) on a Docker Swarm
with one manager and two workers. Caddy serves the frontend and routes API
requests to two FastAPI replicas. One PostgreSQL 16 service runs on the
database worker, where a 10 GiB DigitalOcean Block Storage volume persists
the data across container replacement. A one-shot Alembic task applies schema
migrations as part of a rollout.

The public endpoint uses HTTP on the manager's public IP. Caddy can enable
HTTPS when a DNS name is configured. On December 3, 2026, the homepage and
public health endpoint returned HTTP 200, and Swarm reported both API
replicas and the Caddy and PostgreSQL services running.
[Public health endpoint](http://159.203.60.153/api/health)

![PowerShell verification showing 20 health checks distributed across two API replicas](docs/images/swarm-load-balancing.webp)

*Production load-balancing verification: 20 requests to `/api/health` reached both API replicas, with 10 responses from each replica.*

The deployment workflow checks for new `main` commits with successful CI,
publishes commit-tagged API and Caddy images to GHCR, and deploys them from a
self-hosted Actions runner on the Swarm manager.
[Deployment integration in PR #7](https://github.com/geoffkylin1/ECE-1779-Project/pull/7) ·
[CI run for the merged release](https://github.com/geoffkylin1/ECE-1779-Project/actions/runs/46530360584)

### Continuous deployment evidence

The production CD workflow completed all three stages—discover, publish, and deploy—successfully.

![Successful production CD workflow](docs/images/cd-success.webp)

### DigitalOcean native monitoring

DigitalOcean’s monitoring agent is enabled on the Swarm manager and provides host-level CPU and load metrics.

![DigitalOcean monitoring on the Swarm manager](docs/images/digitalocean-monitoring.webp)

### Production rollout verification

The rollout verification confirmed that all production services were running, the database migration completed successfully, the API was healthy, and the frontend returned HTTP 200.

![Verified production rollout](docs/images/production-rollout.webp)

## AI Assistance & Verification (Summary)

We used AI tools to support CI/CD design, deployment-state diagnosis, and verification planning for Swarm load balancing. AI output was treated as a draft, not an authority. For example, AI initially concluded that CD was incomplete because the public repository contained no rollout workflow; this missed the deliberately private deployment repository and self-hosted runner. We corrected the conclusion by inspecting the private workflow and production Swarm, then verified the system through CI/CD logs, immutable image digests, service replica counts, HTTP health checks, and repeated requests reaching both API replicas. Three representative interactions and our corrections are documented in [ai-session.md](ai-session.md).

## Individual Contributions

Each member's contributions below can be traced to the commits and pull requests in this repository.

### Fanyi Luo (`LFY10`): backend

- Designed the database schema (users, groups, memberships, expenses, expense shares and settlements) with Alembic migrations, storing money as `NUMERIC(12,2)` (PR #6).
- Implemented all 13 FastAPI endpoints with JWT authentication and argon2 password hashing, plus the split, balance and settlement services (PR #6).
- Wrote 59 backend tests, including access-control and group-isolation tests, along with `docs/backend.md` and a demo seed script (PR #6).
- Fixed the integration issues reported after frontend testing (Issue #3) and reviewed the API contract (PR #1).
- [TO CONFIRM: video demo]

### Ting Kan Wu (`roywu0925`): frontend and integration

- Created the initial project skeleton and drafted the API contract that the frontend and backend were both built against (PR #1).
- Built the React and TypeScript frontend, developed against a mock API: accounts, groups and invite codes, expenses with a live split preview, balances, settlements and filtered history, covered by 146 tests (PR #2).
- Tested the frontend end-to-end against the real backend, reported the mismatches in Issue #3, and reviewed and merged the backend (PR #6).
- Built the Caddy image that serves the production frontend, with SPA fallback, caching rules and security headers (PR #5, merged through PR #7).
- Wrote the Motivation, Objectives, Features, User Guide, Individual Contributions and Lessons Learned sections, and integrated the final report (PR #8).

### Zhiyuan Diao (`geoffkylin`, `geoffkylin1`, `zdiao-Perle`): infrastructure and deployment

- Created the original infrastructure: the API Dockerfile, Docker Compose, the Caddy configuration, the Docker Swarm stack, the secret scripts and the deployment runbook (PR #4, merged through PR #7).
- Added the one-shot `migrate` service and CI validation of the production stack, and fixed the PostgreSQL data path on the DigitalOcean Volume (PR #7).
- Merged the integrated deployment into `main` (PR #7).
- Added the sanitized CD workflow, runbook and rollout scripts to this repository (`deploy/cd/`, commit 6cb16d1).
- Deployed SplitMate to the three-node DigitalOcean Swarm and verified the public site. Wrote the Technical Stack, Development Guide and Deployment Information sections (PR #8).

### Zhuoxin Liu (`Aries-bot-xin`): CI/CD, monitoring and resilience

- Built the GitHub Actions CI: backend tests against PostgreSQL, frontend lint, tests and build, container builds and Swarm stack validation (PR #7).
- Built the local Swarm resilience stack with two API replicas and a one-shot migration service, and tested replica failure and recovery (PR #7).
- Set up monitoring with Prometheus, Blackbox Exporter, Alertmanager and a Grafana dashboard, with alert rules and a runbook (PR #7).
- Integrated the backend into the deployment and made the JWT secret required (PR #7), and reviewed the frontend (PR #2).
- Set up continuous deployment: a self-hosted GitHub Actions runner on the Swarm manager node and a three-stage discover, publish and deploy pipeline, and verified the production rollout (API 2/2, Caddy 1/1, PostgreSQL 1/1). The pipeline lives in a private deployment repository; a sanitized copy is in `deploy/cd/`.
- Documented three representative AI-assisted engineering interactions and their technical verification in `ai-session.md`, and wrote the final report's AI Assistance & Verification summary.

## Lessons Learned and Concluding Remarks

### Lessons learned

- **Agree on interfaces before writing code.** We wrote the API contract first, covering every endpoint, field, status code and the money format. The frontend was built against a mock API that followed it, so four people could work in parallel, and connecting the real backend needed only a short list of small fixes (Issue #3) rather than a redesign.
- **Integration is where the bugs hide.** Each part passed its own tests, but the first deployment configuration did not match the backend: it started the wrong application module, used `JWT_SECRET` instead of `JWT_SECRET_KEY`, used the wrong PostgreSQL driver, and never ran migrations. Reviewing the deployment configuration against the backend code before merging exposed all four. The lesson: integrate and run the whole stack as early as possible.
- **Make tests prove what they claim.** To check that the cross-group access tests were not passing by accident, we temporarily removed the membership check from the mock API and confirmed that the frontend's cross-group tests failed. A test that cannot fail is not evidence.
- **Keep state in one place.** Stateless API replicas made scaling and recovery simple: Swarm can replace a failed replica, and any replica can serve any request. The cost is that all state lives in a single PostgreSQL service on one volume, which is our main single point of failure.
- **Exact money needs one rule everywhere.** Storing money as `NUMERIC(12,2)` and splitting in integer cents, with the same leftover-cent rule in the frontend preview and the backend, means every split adds up exactly to the total.
- **Treat AI output as a draft, not an answer.** AI helped us reason about CI/CD and verification, but one assessment incorrectly inferred that CD was incomplete from the public repository alone. Checking the private deployment repository, self-hosted runner, rollout logs, and production health corrected that conclusion. Details are in [`ai-session.md`](ai-session.md).

### Concluding remarks

SplitMate turns a familiar everyday problem, splitting shared costs fairly, into a complete cloud-native application: exact equal splits, live balances and settlements, a private shared history, replicated API services on Docker Swarm, persistent PostgreSQL storage, monitoring, and automated testing and deployment. With more time, we would attach a domain to enable HTTPS, remove the database single point of failure with a managed or replicated PostgreSQL and automatic backups, add custom split amounts, and move monitoring and alerting into the production deployment.

## Video Demo

TODO (Fanyi): video URL
