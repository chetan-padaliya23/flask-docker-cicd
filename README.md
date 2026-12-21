# Flask + PostgreSQL on Docker Compose (with CI/CD)

A small Flask web app that reads a list of students from a PostgreSQL database, packaged as a production-style Docker setup. Every `git push` to `main` automatically builds the image and pushes it to Docker Hub through GitHub Actions.

## Architecture

```
Browser ──:5000──> Flask app (gunicorn) ──"db":5432──> PostgreSQL 16
                                                          │
                                                   named volume (data survives)
```

- Both services run on a Compose-managed network and find each other by service name (`db`).
- The database is not exposed to the host, only the app is (port 5000).

## Tech stack

Docker, Docker Compose, Python (Flask), gunicorn, PostgreSQL 16, GitHub Actions, Docker Hub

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

## Author

Chetan Padaliya, [GitHub](https://github.com/chetan-padaliya23) · [Docker Hub](https://hub.docker.com/u/chetan2308)

