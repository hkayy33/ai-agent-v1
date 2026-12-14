
#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
COMPOSE_FILE="$PROJECT_ROOT/compose.yaml"
LOCK_FILE="/tmp/engineer-task-runner.lock"
CONTAINER="engineer"
CONFIG_DIR="$HOME/.config/ai-agent"

usage() {
  echo "Usage: $0 <project-name> <task-prompt> [--account <Hassan_personal|FOSIS|Madrasah|Rivetio>]" >&2
  exit 2
}

[[ $# -ge 2 ]] || usage

PROJECT_NAME="$1"
shift

ACCOUNT="Hassan_personal"
if [[ "${!#}" == "--account" ]]; then
  echo "Missing account value after --account." >&2
  exit 2
fi

ARGS=("$@")
PROMPT_ARGS=()
i=0
while (( i < ${#ARGS[@]} )); do
  if [[ "${ARGS[$i]}" == "--account" ]]; then
    (( i + 1 < ${#ARGS[@]} )) || usage
    ACCOUNT="${ARGS[$((i + 1))]}"
    ((i += 2))
  else
    PROMPT_ARGS+=("${ARGS[$i]}")
    ((i += 1))
  fi
done

PROMPT="${PROMPT_ARGS[*]}"

[[ "$PROJECT_NAME" =~ ^[a-zA-Z0-9._-]+$ ]] || {
  echo "Invalid project name." >&2
  exit 2
}

case "$ACCOUNT" in
  Hassan_personal) TOKEN_FILE="$CONFIG_DIR/github-token" ;;
  FOSIS)           TOKEN_FILE="$CONFIG_DIR/github-fosis-token" ;;
  Madrasah)        TOKEN_FILE="$CONFIG_DIR/github-madrasah-token" ;;
  Rivetio)         TOKEN_FILE="$CONFIG_DIR/github-rivetio-token" ;;
  *)
    echo "Unknown GitHub account: $ACCOUNT" >&2
    exit 2
    ;;
esac

PROJECT_DIR="$PROJECT_ROOT/workspace/projects/$PROJECT_NAME"
[[ -d "$PROJECT_DIR" ]] || {
  echo "Project directory not found: $PROJECT_DIR" >&2
  exit 2
}

[[ -f "$TOKEN_FILE" && -s "$TOKEN_FILE" ]] || {
  echo "GitHub token for '$ACCOUNT' is missing or empty: $TOKEN_FILE" >&2
  exit 2
}

TOKEN="$(tr -d '\r\n' < "$TOKEN_FILE")"
[[ -n "$TOKEN" ]] || {
  echo "GitHub token for '$ACCOUNT' is empty." >&2
  exit 2
}

exec 9>"$LOCK_FILE"
flock 9

cd "$PROJECT_ROOT"

WAS_RUNNING="$(docker inspect -f '{{.State.Running}}' "$CONTAINER" 2>/dev/null || echo false)"
STARTED_BY_RUNNER=false

if [[ "$WAS_RUNNING" != "true" ]]; then
  echo "Starting Engineer container..."
  docker compose -f "$COMPOSE_FILE" up -d "$CONTAINER"
  STARTED_BY_RUNNER=true
fi

cleanup() {
  unset TOKEN
  if [[ "$STARTED_BY_RUNNER" == "true" ]]; then
    echo "Stopping Engineer container..."
    docker compose -f "$COMPOSE_FILE" stop "$CONTAINER" || true
  fi
}
trap cleanup EXIT

echo "Running Codex task in project: $PROJECT_NAME (GitHub account: $ACCOUNT)"

docker exec -i -e GH_TOKEN="$TOKEN" \
  -w "/workspace/projects/$PROJECT_NAME" \
  "$CONTAINER" \
  sh -lc 'git config --global credential.helper "!f() { echo username=x-access-token; echo password=\$GH_TOKEN; }; f"; exec codex exec --sandbox danger-full-access -' \
  < <(printf '%s' "$PROMPT")

echo "Codex task finished."
