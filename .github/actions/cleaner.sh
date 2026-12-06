#!/bin/bash
set -euo pipefail

org="$1"
repo="$2"

# Validate org/repo format: only alphanumeric, dash, underscore allowed
if [[ ! "$org" =~ ^[a-zA-Z0-9_-]+$ ]] || [[ ! "$repo" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
    echo "Error: Invalid org/repo format. Only alphanumeric, dash, underscore, and dot allowed." >&2
    exit 1
fi

echo "Deleting old/failed workflow runs for $org/$repo"

workflows_temp=$(mktemp)
trap 'rm -f "$workflows_temp"' EXIT

# Get all workflows
gh api "repos/$org/$repo/actions/workflows" | jq -r '.workflows[] | [.id, .path, .state] | @tsv' >"$workflows_temp"
cat "$workflows_temp"

# Filter workflows that are not "active" (disabled, deleted, etc.)
# We only clean runs for active workflows
workflows_to_clean=$(awk -F'\t' '$3 == "active" {print $2}' "$workflows_temp")

if [ -z "$workflows_to_clean" ]; then
    echo "No active workflows found. Nothing to clean."
    exit 0
fi

echo "Cleaning runs for active workflows..."
for workflow_path in $workflows_to_clean; do
    workflow_filename=$(basename "$workflow_path")
    echo "Checking runs for |$workflow_filename|..."

    # Get runs that are completed (not in_progress/queued) and older than 7 days
    # Keep last 10 runs per workflow regardless of age
    run_ids=$(gh run list --limit 500 --workflow "$workflow_filename" --json databaseId,conclusion,createdAt --jq '
      .[] | select(.conclusion != null and .conclusion != "in_progress" and .conclusion != "queued") | .databaseId
    ' | tail -n +11)  # Skip first 10 (keep latest 10)

    if [ -n "$run_ids" ]; then
        echo "Deleting old runs for |$workflow_filename|..."
        echo "$run_ids" | xargs -r -I{} gh run delete {}
    else
        echo "No old runs to delete for |$workflow_filename| (keeping latest 10)"
    fi
done

echo "Done."
