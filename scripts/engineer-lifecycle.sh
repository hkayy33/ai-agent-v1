#!/usr/bin/env bash
set -euo pipefail

CONTAINER="engineer"
ACTION="${1:-}"

case "$ACTION" in
  status)
    docker inspect --format '{{.State.Status}}' "$CONTAINER"
    ;;

  start)
    STATUS="$(docker inspect --format '{{.State.Status}}' "$CONTAINER")"

    if [[ "$STATUS" == "running" ]]; then
      echo "Engineer is already running."
    else
      docker start "$CONTAINER"
    fi
    ;;

  *)
    echo "Usage: $0 {status|start}" >&2
    exit 2
    ;;
esac
