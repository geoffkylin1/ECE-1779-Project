# AI Interaction Record

This file documents three representative AI-assisted interactions that affected SplitMate. The team treated AI output as a starting point and verified important claims against repository state, CI/CD logs, deployment status, and production behaviour.

## 1. Checking Whether Continuous Deployment Was Complete

### Prompt

> 所以 CD 现在是整完了吗？请检查整个小组的项目，不只是我的部分。
>
> *English translation: Has our CD work been completed? Please check the entire project rather than only my part.*

### AI Response

The AI initially concluded that production CD had not been completed because the public repository contained CI but did not show a production rollout workflow, GitHub Environment, or deployment record. This conclusion was incomplete because it treated the public repository as the only source of deployment information.

### What Our Team Did With It

- We confirmed that the production workflow intentionally runs from the private `splitmate-deploy` repository.
- We checked the self-hosted runner on `splitmate-manager-1` and inspected the production Swarm instead of accepting the initial conclusion.
- We ran the three-stage `discover -> publish -> deploy` workflow and verified API `2/2`, Caddy `1/1`, PostgreSQL `1/1`, frontend HTTP `200`, and API health status `ok`.
- We placed sanitized workflow files and deployment instructions under `deploy/cd/` without exposing production secrets.

## 2. Designing and Validating the Production CD Workflow

### Prompt

> 现在开始带我继续完成 CD。如何把公开仓库构建的镜像部署到 DigitalOcean 的三节点 Docker Swarm，同时不把生产凭据放在公开仓库？
>
> *English translation: Help me finish CD. How can we deploy images built from the public repository to our three-node DigitalOcean Docker Swarm without storing production credentials in the public repository?*

### AI Response

The AI suggested separating public CI from privileged deployment. It proposed using a private deployment repository, a self-hosted GitHub Actions runner on the Swarm manager, immutable image digests, and post-deployment health checks.

### What Our Team Did With It

- We adapted the suggestion into the private `splitmate-deploy` repository.
- We registered the manager runner as a systemd service.
- We implemented the `discover`, `publish`, and `deploy` jobs.
- We verified Docker access, anonymous GHCR image pulls, image digests, service replica counts, and application health.
- The successful production rollout left the API at `2/2` replicas and Caddy at `1/1`.

## 3. Verifying Load Balancing After the Caddy Fix

### Prompt

> 队友发现连续访问 `/api/health` 总是返回同一个 replica ID。部署 Caddy 修复后，我需要做什么，以及如何验证两个 API 副本的负载均衡？
>
> *English translation: A teammate found that repeated requests to `/api/health` always returned the same replica ID. What should I do after deploying the Caddy fix, and how should I verify load balancing across the two API replicas?*

### AI Response

The AI explained that the reverse proxy could reuse one upstream HTTP connection. It recommended disabling upstream keep-alive and then sending multiple requests while grouping the returned replica IDs. It also noted that the distribution did not need to be exactly equal; both replicas only needed to receive requests.

### What Our Team Did With It

- A teammate reproduced the behaviour locally and added `transport http { keepalive off }` to the Caddy `/api` reverse proxy in PR #9.
- We reviewed the change, required CI to pass, merged it, and deployed it through the CD workflow.
- We sent 20 requests to `/api/health` and observed responses from both `c3ae1897857f` and `db5e02f22c68`.
- This confirmed that requests reached both API replicas after the fix.
