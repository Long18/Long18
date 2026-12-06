#!/bin/bash
set -euo pipefail

org="$1"
repo="$2"
workflow_name="$3"

echo "Deleting runs for workflow |$workflow_name| in $org/$repo"

# Delete all runs for the specified workflow (with confirmation via workflow_dispatch)
gh run list --limit 500 --workflow "$workflow_name" --json databaseId |
    jq -r '.[] | .databaseId' |
    xargs -r -I{} gh run delete {}

echo "Done."
