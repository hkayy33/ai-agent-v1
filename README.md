# ai-agent-v1

Docker-based engineer environment and host lifecycle scripts for running Codex tasks against separately supplied application projects.

## New VM prerequisites

- Ubuntu 24.04 (or a compatible Linux host), Docker Engine, Docker Compose v2, Git, and Bash.
- A user with permission to run Docker and own UID/GID 1000 on the host, matching the container's `engineer` account.
- Network access to Ubuntu, NodeSource, GitHub CLI, .NET package sources, npm, and GitHub Container Registry during builds.
- Interactive GitHub CLI authentication for the `engineer` service. The GitHub CLI configuration is persisted in the external volume below.
- Codex CLI authentication in its own external volume. Complete Codex login in the container (or seed the volume using a secure, documented credential transfer process).

## Configuration and credentials

The compose file mounts the external Docker volumes `engineer-gh-auth` at `/home/engineer/.config/gh` and `engineer-codex-auth` at `/home/engineer/.codex`. Create them before starting Compose:

```sh
docker volume create engineer-gh-auth
docker volume create engineer-codex-auth
```

Start the service, then authenticate GitHub CLI interactively inside the mounted volume:

```sh
docker compose up -d --build engineer
docker compose exec engineer gh auth login
```

Never place token values in this repository, Compose YAML, shell arguments, logs, or image layers. `scripts/run-task.sh` expects account-specific token files under the host user's `$HOME/.config/ai-agent/` (`github-token`, `github-fosis-token`, `github-madrasah-token`, or `github-rivetio-token`); create only the needed file outside the repository with restrictive permissions (`umask 077`, mode 600). The script reads the selected file at runtime and passes it to the container as `GH_TOKEN`. No `.env` file or repository-defined environment variables are required. GitHub Actions receives an ephemeral `GITHUB_TOKEN` for GHCR publication; this is not a manually configured repository secret.

Codex authentication is stored only in `engineer-codex-auth`. Do not mount host projects or credential directories into image build contexts. CI authenticates to GHCR with the ephemeral `GITHUB_TOKEN`; no long-lived registry secret is required.

## Build and run

Build base first, followed by the derived images:

```sh
docker build -t base-env:latest docker/base
docker build -t browser:latest docker/browser
docker build -t engineer-fullstack:latest docker/fullstack
```

Create the runtime directories and start the services:

```sh
mkdir -p workspace/projects workspace/screenshots
docker compose up -d --build
```

`workspace/projects` and `workspace/screenshots` are host bind mounts, intentionally supplied separately from this migration. Put application repositories under `workspace/projects/<project-name>` before calling `scripts/run-task.sh <project-name> "task prompt"`. The engineer and browser services share the screenshot directory. Use `scripts/host/start-engineer.sh`, `scripts/host/stop-engineer.sh`, and `scripts/host/check-engineer-idle.sh` for host lifecycle management. The idle checker defaults to dry-run; pass `--execute` to stop an eligible container.

## CI

The workflow runs shell syntax and Compose configuration checks, scans the checked-out tree with Gitleaks, and builds base, browser, and fullstack images in dependency order. Pull requests build locally without pushing. Pushes to `main` publish all three images to GHCR using `GITHUB_TOKEN` and the minimum package write permission. No application project checkout is needed.

## Migration scope and exclusions

This repository contains only the approved Docker definitions, lifecycle/task scripts, Compose file, GitHub workflow, ignore rules, and migration documentation. Application projects, workspace contents, screenshots, `.hermes` data, Codex/GitHub auth state, local environment files, backups (`*.bak`, `*.backup-*`), and source `.git` metadata are excluded. Recreate runtime directories and volumes on each VM; never migrate credentials through Git.

## Security controls

- Secret and environment/auth/runtime files, databases, sessions, logs, caches, dependency trees, generated output, and workspace data are ignored.
- CI performs secret scanning and grants `packages: write` only to the `main` image publication job.
- Credentials are runtime inputs held in restricted host files or external Docker volumes, never Docker build arguments or image layers.
- Images run as the non-root `engineer` user except during package installation in derived-image build steps.
