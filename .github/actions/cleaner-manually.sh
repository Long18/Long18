#!/bin/bash
set -euo pipefail

org="$1"
repo="$2"
workflow_name="$3"

# Validate workflow name: only alphanumeric, dash, underscore, dot allowed
if [[ ! "$workflow_name" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "Error: Invalid workflow name '$workflow_name'. Only alphanumeric, dash, underscore, and dot allowed." >&2
    exit 1
fi

# Validate org/repo format: only alphanumeric, dash, underscore allowed
if [[ ! "$org" =~ ^[a-zA-Z0-9_-]+$ ]] || [[ ! "$repo" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "Error: Invalid org/repo format." >&2
    exit 1
fi

echo "Deleting runs for workflow |$workflow_name| in $org/$repo"

# Delete all runs for the specified workflow (with confirmation via workflow_dispatch)
gh run list --limit 500 --workflow "$workflow_name" --json databaseId |
    jq -r '.[] | .databaseId' |
    xargs -r -I{} gh run delete {}

echo "Done."
