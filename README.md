# Flask + PostgreSQL: Docker Compose to Kubernetes (GitOps)

A small Flask web app that reads a list of students from a PostgreSQL database. It runs with Docker Compose, and on Kubernetes with a full CI/CD and GitOps pipeline (GitHub Actions, Argo CD, Helm, Prometheus and Grafana).

## Architecture

```
Browser ──:5000──> Flask app (gunicorn) ──"db":5432──> PostgreSQL 16
                                                          │
                                                   named volume (data survives)
```

- Both services run on a Compose-managed network and find each other by service name (`db`).
- The database is not exposed to the host, only the app is (port 5000).

## Tech stack

Docker, Docker Compose, Python (Flask), gunicorn, PostgreSQL 16, GitHub Actions, Docker Hub, Kubernetes (kind), Helm, Traefik, Argo CD, Prometheus, Grafana

## Features

- **Small image:** `python:3.12-alpine` base
- **Secure by default:** app runs as a non-root user, passwords come from `.env` (never committed)
- **Production server:** gunicorn instead of the Flask dev server
- **Reliable startup:** Postgres healthcheck, and the app starts only when the DB is `healthy`
- **Self-healing:** `restart: unless-stopped` on the app
- **Resource limits:** app capped at 128 MB RAM and 0.5 CPU
- **Persistent data:** named Docker volume for Postgres
- **Auto-initialised DB:** `init.sql` creates and seeds the `students` table on first start
- **Layer-cache friendly Dockerfile:** dependencies are installed before app code is copied
- **CI/CD:** GitHub Actions builds and pushes `latest` and a commit-SHA tag to Docker Hub

## Project structure

```
.
├── app.py                      # Flask app
├── requirements.txt            # Python dependencies
├── Dockerfile                  # Image definition
├── compose.yaml                # App + DB services
├── init.sql                    # Creates and seeds the students table
├── .env.example                # Template for secrets
├── .dockerignore
├── .gitignore
└── .github/workflows/docker.yml  # CI/CD pipeline
```

## Run locally

Requirements: Docker and Docker Compose.

```bash
git clone https://github.com/chetan-padaliya23/flask-docker-cicd.git
cd flask-docker-cicd
cp .env.example .env        # then set your own DB_PASSWORD in .env
docker compose up -d
```

Open http://localhost:5000 and you should see the students list.

Useful commands:

```bash
docker compose ps           # status and health
docker compose logs -f app  # follow app logs
docker compose down         # stop and remove containers (data is kept)
docker compose down -v      # also delete the database volume
```

## Configuration

| Variable | Purpose |
|---|---|
| `DB_PASSWORD` | Password for the Postgres `postgres` user (set in `.env`) |

The other settings (`DB_HOST`, `DB_USER`, `DB_NAME`) are defined in `compose.yaml`.

## CI/CD

```
git push (main) ──> GitHub Actions ──> build image ──> push to Docker Hub
                                                       ├─ chetan2308/flaskapp:latest
                                                       └─ chetan2308/flaskapp:<commit-sha>
```

- Docker Hub credentials are stored as GitHub Actions secrets (`DOCKERHUB_USERNAME`, `DOCKERHUB_TOKEN`), never in code.
- Every image is tagged with its commit SHA, so any version can be traced to its exact code and rolled back by changing the tag in `compose.yaml`.

## Troubleshooting

- **`port is already allocated`:** something else uses port 5000. Stop it, or change the host port in `compose.yaml` (for example `"5001:5000"`).
- **`password authentication failed` after changing `DB_PASSWORD`:** Postgres only sets its password when the volume is created. Run `docker compose down -v` to recreate it, or change the password inside the database.
- **`init.sql` changes have no effect:** it only runs on an empty volume. Use `docker compose down -v` first.
- **App returns 500:** check `docker compose logs app`; the last line of the traceback is usually the cause.

## What I learned

- Images vs containers, layers and build cache, and why instruction order in a Dockerfile matters
- Volumes vs bind mounts, and why databases always need a named volume
- Custom networks and Docker DNS (service-name based communication)
- Docker Compose: healthchecks, `depends_on` conditions, restart policies, resource limits
- Running as a non-root user and using a production WSGI server
- Multi-stage builds and image-size optimisation
- Keeping secrets out of Git (`.env`, `.gitignore`, GitHub Secrets)
- Building a CI/CD pipeline with GitHub Actions and Docker Hub
- Debugging from logs, and verifying a project with a fresh `git clone`

## Kubernetes and GitOps

The same app also runs on Kubernetes. Every push to `main` is built, tested on a temporary cluster, and deployed by Argo CD without any manual `kubectl`.

```
git push (main)
   |
   v
GitHub Actions
   |-- build image --> Docker Hub (:latest and :<commit-sha>)
   |-- test on a temporary kind cluster (Postgres + Flask + smoke test)
   '-- commit the new image tag to k8s/flask-app.yaml
   |
   v
Argo CD (watches Git, auto-sync + self-heal)
   |
   v
Kubernetes (kind)
   Traefik Ingress --> Flask (2 pods, HPA 2-5) --> Postgres StatefulSet + PVC
Prometheus + Grafana for monitoring
```

### What is in `k8s/` (deployed by Argo CD)

- `flask-app.yaml`: Deployment with readiness and liveness probes, resource requests/limits, DB password read from a Secret
- `flask-svc.yaml`, `flask-hpa.yaml`: Service and HorizontalPodAutoscaler (CPU 50%, 2 to 5 replicas)
- `postgres-sts.yaml`, `postgres-svc.yaml`: Postgres as a StatefulSet with its own PVC and a `pg_isready` readiness probe
- `postgres-netpol.yaml`: NetworkPolicy, only Flask and the backup job can reach Postgres on 5432
- `pg-backup.yaml`: CronJob that dumps the database every night to its own PVC
- `ingress.yaml`: Ingress for `flask.localhost` through Traefik

### What is in `infra/` (cluster setup, not deployed by Argo CD)

`kind-config.yaml` (1 control-plane + 2 workers), `traefik-values.yaml`, `prometheus-values.yaml`, `grafana-values.yaml`, `argocd-app.yaml`, and the Grafana dashboard as JSON.

### Run it on Kubernetes (kind)

Requirements: Docker, kind, kubectl, Helm, and free host ports 80 and 443. Tested with kind v0.33.0 (Kubernetes v1.37), kubectl v1.36.1, Helm v3.22.2 and the Traefik chart 43.3.0. Newer chart versions may need small changes.

```bash
kind create cluster --name learn --config infra/kind-config.yaml

# Ingress controller
helm repo add traefik https://helm.traefik.io/traefik
helm install traefik traefik/traefik -n traefik --create-namespace -f infra/traefik-values.yaml

# Metrics for the HPA (--kubelet-insecure-tls is for local kind only)
helm repo add metrics-server https://kubernetes-sigs.github.io/metrics-server/
helm install metrics-server metrics-server/metrics-server -n kube-system --set 'args={--kubelet-insecure-tls}'

# The DB secret is NOT in Git, create it by hand
kubectl create secret generic db-secret --from-literal=POSTGRES_PASSWORD=<your-password>

# Argo CD, then let it deploy k8s/ from this repo
kubectl create namespace argocd
kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl apply -f infra/argocd-app.yaml

# Once postgres-0 is Running, create the students table
kubectl exec -i postgres-0 -- psql -U postgres < init.sql
```

Then open http://flask.localhost to see the students list.

### Problems I hit and how I solved them

- **DNS broke after a laptop restart:** pods got `Could not resolve host`. CoreDNS logs showed it had started before the API server was ready ("waiting for Kubernetes API"). `kubectl rollout restart deployment coredns -n kube-system` fixed it.
- **Traefik rollout stuck in `Pending`:** Traefik uses `hostPort`, and a node can give a port to only one pod, so the new pod could not start while the old one held it. `describe pod` events showed it. Deleting the old pod fixed it.
- **CI failed with `psql` "server not running":** Postgres had no readiness probe, so Kubernetes marked it Ready while the database was still initialising. Added a `pg_isready` probe.
- **`ingress-nginx` is retired:** I used Traefik instead.
- **Helm schema error:** the Traefik chart expects `service.spec.type`, not `service.type`. `helm show values` showed the real key.
- **`OOMKilled` (exit code 137):** reproduced it on purpose with a memory limit lower than the usage. The container logs were empty because the kernel kills the process without warning.
- **Config drift:** deleting a Service or changing an image by hand gets reverted by Argo CD self-heal, and the readiness probe stopped a bad image from taking traffic.

### What I learned (Kubernetes)

- Pods, Deployments, ReplicaSets, rolling updates and rollbacks
- Services, cluster DNS, Ingress, NodePort, NetworkPolicy
- ConfigMaps, Secrets, PersistentVolumeClaims, StatefulSets, taking a `pg_dump` backup and restoring it
- Readiness and liveness probes, requests and limits, HPA
- Reading `describe`, Events and logs to debug `Pending`, `CrashLoopBackOff`, `ImagePullBackOff`, `OOMKilled`
- RBAC basics, Helm charts (templates, values, upgrade, rollback)
- GitOps with Argo CD, and CI that updates the image tag in Git
- Prometheus and Grafana for cluster monitoring

### Limitations and next steps

- Runs on a local kind cluster, not on a cloud cluster
- The DB Secret is created by hand and kept out of Git (next: Sealed Secrets or External Secrets)
- Backups run daily as a CronJob (`pg_dump` to a PVC, 7-day retention) and a restore test was done, but they live in the same cluster, so off-cluster backup storage is the next step
- Grafana has no persistent storage, so the dashboard is kept as JSON in `infra/`
- Flask has no `/metrics` endpoint yet, so Prometheus shows cluster metrics, not app metrics

## Author

Chetan Padaliya, [GitHub](https://github.com/chetan-padaliya23) · [Docker Hub](https://hub.docker.com/u/chetan2308)

