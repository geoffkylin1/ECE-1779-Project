# SplitMate

## Team Information

TODO (all): name, student number, preferred email

| Name | Student number | Preferred email |
|---|---|---|
| Fanyi Luo | TODO | TODO |
| Ting Kan Wu | TODO | TODO |
| Zhiyuan Diao | TODO | TODO |
| Zhuoxin Liu | TODO | TODO |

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

TODO (Zhiyuan)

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
| Deployment on DigitalOcean | [TO CONFIRM: live URL and cluster size] |
| Orchestration (Docker Swarm) | Two stateless API replicas with health checks every 10 seconds, automatic restart on failure, rolling updates with automatic rollback, and Docker secrets for the JWT key and database password. |
| Monitoring | In our Swarm test environment, Blackbox Exporter probes `/api/health` through Caddy every 5 seconds, Prometheus stores the results, Alertmanager fires on downtime (20 s) or slow responses (over 2 s), and Grafana shows a four-panel dashboard. |
| Advanced feature: Security | Hashed passwords, JWT authentication, a membership check on every group endpoint (401, then 404, then 403), automated cross-group access tests on both the frontend and the backend, Docker secrets, HTTPS through Caddy and security headers. |
| Advanced feature: CI/CD | GitHub Actions runs backend tests against PostgreSQL, frontend lint, tests and build, and container builds, and validates the Swarm stack files on every pull request and push. [TO CONFIRM: automated deployment] |

## User Guide

TODO (Ting Kan)

## Development Guide

TODO (Zhiyuan)

<!-- Existing content — Zhiyuan to revise -->

### SplitMate

SplitMate is a cloud-native shared-expense tracker for students, roommates, and
small groups. The planned application uses FastAPI, React, PostgreSQL, Caddy,
Docker Compose, and Docker Swarm on DigitalOcean.

#### Current repository state

The repository currently contains the API and deployment foundation. The
business APIs, schema/migrations, and React frontend are developed by their
respective owners and will integrate with these containers.

```text
.
├── compose.yaml                 # Local Caddy/API/PostgreSQL stack
├── Dockerfile                   # Non-root FastAPI runtime image
├── deploy/
│   ├── caddy/Caddyfile          # Local HTTP / production automatic HTTPS
│   ├── swarm-stack.yaml         # Replicated production stack
│   └── swarm.env.example        # Non-secret deployment settings
├── docs/
│   ├── api-contract.md
│   └── infrastructure.md        # DigitalOcean and Swarm runbook
├── scripts/
│   ├── container-entrypoint.sh  # Loads Docker secret files
│   ├── create-swarm-secrets.sh
│   └── deploy-swarm.sh
├── src/
└── tests/
```

#### Run locally with Docker

```bash
cp .env.example .env
docker compose up --build --detach
curl http://localhost:8080/api/health
```

Open <http://localhost:8080>. View or stop the stack with:

```bash
docker compose ps
docker compose logs --follow
docker compose down
```

The named PostgreSQL volume survives `docker compose down`.

#### Run tests without Docker

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python -m pytest
```

#### Deploy to DigitalOcean

Follow [the infrastructure runbook](docs/infrastructure.md). It covers Swarm
ports and initialization, the DigitalOcean Volume, node labels, external
secrets, Caddy HTTPS, deployment, and the required failure/persistence demos.

#### Monitoring and resilience

The local Docker Swarm test stack includes two API replicas and a complete
monitoring path using Blackbox Exporter, Prometheus, Alertmanager, and Grafana.

The monitoring dashboard displays application health, HTTP status, recent
availability, and health-check response time. Prometheus triggers a critical
alert when the application health endpoint remains unavailable for 20 seconds.

Follow the [monitoring and resilience runbook](docs/monitoring.md) for local
deployment, dashboard access, alert testing, API failure recovery, and database
persistence verification.

#### Collaboration

Do not push directly to `main`. Create a `feature/`, `fix/`, `docs/`, or
`chore/` branch, use Conventional Commit messages, run tests, and open a pull
request for teammate review. Never commit `.env` files or production secrets.

## Deployment Information

TODO (Zhiyuan)

## AI Assistance & Verification (Summary)

TODO (Zhuoxin) — summary only; details in ai-session.md

## Individual Contributions

TODO (Ting Kan)

## Lessons Learned and Concluding Remarks

TODO (Ting Kan)

## Video Demo

TODO (Fanyi): video URL
