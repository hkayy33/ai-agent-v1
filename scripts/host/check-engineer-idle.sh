#!/usr/bin/env bash

set -euo pipefail

CONTAINER="engineer"
IDLE_MINUTES=30
SESSIONS="/home/engineer/.codex/sessions"
MODE="${1:---dry-run}"

if [[ "$MODE" != "--dry-run" && "$MODE" != "--execute" ]]; then
    echo "Usage: $0 [--dry-run|--execute]" >&2
    exit 1
fi

STATE_DIR="$HOME/.local/state/engineer"
ACTIVE_DIR="$STATE_DIR/active-calls"
mkdir -p "$STATE_DIR" "$ACTIVE_DIR"
exec 9>"$STATE_DIR/activity.lock"
if ! flock -n 9; then
    echo "Engineer activity transition in progress; keeping container running."
    exit 0
fi

if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
    echo "ERROR: Container not found; doing nothing."
    exit 1
fi

if [[ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" != "true" ]]; then
    echo "Container is already stopped."
    exit 0
fi

# Protect actual in-flight commands, not the persistent Hermes session.
STATE_DIR="$HOME/.local/state/engineer"
ACTIVE_DIR="$STATE_DIR/active-calls"

if [[ -d "$ACTIVE_DIR" ]] &&
   [[ -n "$(find "$ACTIVE_DIR" -maxdepth 1 -type f -print -quit)" ]]; then
    echo "Engineer commands are still tracked as active; keeping container running."
    exit 0
fi

# Give a newly started container at least 30 minutes.
STARTED="$(docker inspect -f '{{.State.StartedAt}}' "$CONTAINER")"
START_EPOCH="$(date -d "$STARTED" +%s)"
NOW="$(date +%s)"

if (( NOW - START_EPOCH < IDLE_MINUTES * 60 )); then
    echo "Container started less than 30 minutes ago; keeping it running."
    exit 0
fi

# Read Codex session logs and determine whether a task is unfinished.
RESULT="$(docker exec -i "$CONTAINER" node - "$SESSIONS" <<'NODE'
const fs = require("fs");
const path = require("path");

const root = process.argv[2];
const now = Date.now();
const activeWindow = 8 * 60 * 60 * 1000;

function timeMs(value) {
  if (typeof value === "number") {
    return value < 1e12 ? value * 1000 : value;
  }
  if (typeof value === "string") {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? 0 : parsed;
  }
  return 0;
}

if (!fs.existsSync(root) || !fs.statSync(root).isDirectory()) {
  console.log("UNKNOWN");
  process.exit(0);
}

const files = [];

function walk(dir) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walk(full);
    } else if (entry.isFile() && entry.name.endsWith(".jsonl")) {
      files.push(full);
    }
  }
}

try {
  walk(root);
} catch {
  console.log("UNKNOWN");
  process.exit(0);
}

let latestCompletion = 0;
let activeTask = false;
let readableFiles = 0;

for (const file of files) {
  try {
    const stat = fs.statSync(file);
    const lines = fs.readFileSync(file, "utf8").split("\n");
    let lastUser = 0;
    let lastComplete = 0;

    for (const line of lines) {
      if (!line.trim()) continue;

      let item;
      try {
        item = JSON.parse(line);
      } catch {
        continue;
      }

      const payload = item.payload || {};
      const timestamp = timeMs(item.timestamp);

      if (
        item.type === "response_item" &&
        payload.type === "message" &&
        payload.role === "user"
      ) {
        lastUser = Math.max(lastUser, timestamp);
      }

      if (
        item.type === "event_msg" &&
        payload.type === "task_complete"
      ) {
        lastComplete = Math.max(
          lastComplete,
          timeMs(payload.completed_at) || timestamp
        );
      }
    }

    readableFiles++;

    latestCompletion = Math.max(latestCompletion, lastComplete);

    // Ignore stale, abandoned session logs older than eight hours.
    if (
      lastUser > lastComplete &&
      now - stat.mtimeMs < activeWindow
    ) {
      activeTask = true;
    }
  } catch {
    console.log("UNKNOWN");
    process.exit(0);
  }
}

if (activeTask) {
  console.log("ACTIVE");
} else if (readableFiles > 0 && latestCompletion > 0) {
  console.log("COMPLETE:" + Math.floor(latestCompletion / 1000));
} else {
  console.log("UNKNOWN");
}
NODE
)" || {
    echo "ERROR: Could not inspect Codex logs; keeping container running."
    exit 1
}

case "$RESULT" in
    ACTIVE)
        echo "Unfinished Codex task detected; keeping container running."
        exit 0
        ;;
    COMPLETE:*)
        LAST_COMPLETE="${RESULT#COMPLETE:}"
        ;;
    *)
        echo "ERROR: Codex activity state is unknown; keeping container running."
        exit 1
        ;;
esac

NOW="$(date +%s)"
IDLE_SECONDS=$((NOW - LAST_COMPLETE))

if (( IDLE_SECONDS < IDLE_MINUTES * 60 )); then
    echo "Last Codex task completed ${IDLE_SECONDS}s ago; keeping container running."
    exit 0
fi

if [[ "$MODE" == "--dry-run" ]]; then
    echo "DRY RUN: Idle for at least 30 minutes; eligible to stop."
    exit 0
fi

echo "Stopping idle engineer container..."
docker stop "$CONTAINER"
