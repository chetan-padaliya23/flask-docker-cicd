# Flask + Postgres Docker Compose App

Flask app jo Postgres se students ki list padhti hai.

## Tech
Docker, Docker Compose, Flask, gunicorn, PostgreSQL, GitHub Actions

## Features
- Alpine base image, non-root user
- Postgres healthcheck + restart policy + memory limit
- Password `.env` se, code mein nahi
- CI/CD: git push par image Docker Hub par build + push

## Run
docker compose up -d

cp .env.example .env
# .env mein apna password daalo
docker compose up -d
