#!/bin/bash
set -euo pipefail

CONTAINER="engineer"

echo "INFO: Checking container '$CONTAINER'..."

# Verify the container exists
if ! docker inspect "$CONTAINER" >/dev/null 2>&1; then
    echo "ERROR: Container '$CONTAINER' does not exist." >&2
    exit 1
fi

# Check whether the container is running
if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" = "false" ]; then
    echo "INFO: Container is stopped. Starting it..."

    if docker start "$CONTAINER"; then
        echo "SUCCESS: Container started."
    else
        echo "ERROR: Failed to start container." >&2
        exit 1
    fi
else
    echo "INFO: Container is already running."
fi

echo "SUCCESS: Container status check complete."
exit 0
