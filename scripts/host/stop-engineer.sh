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
if [ "$(docker inspect -f '{{.State.Running}}' "$CONTAINER")" = "true" ]; then
    echo "INFO: Container is running. Stopping it..."

    if docker stop "$CONTAINER"; then
        echo "SUCCESS: Container stopped."
    else
        echo "ERROR: Failed to stop container." >&2
        exit 1
    fi
else
    echo "INFO: Container is already stopped."
fi

echo "SUCCESS: Container status check complete."
exit 0
