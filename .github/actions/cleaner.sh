#!/usr/bin/env bash
set -Eeuo pipefail

# Usage: bash cleaner.sh owner/repository

repository_full_name="${1:-}"

if [[ ! "$repository_full_name" =~ ^[a-zA-Z0-9_-]+/[a-zA-Z0-9_.-]+$ ]]; then
    echo "Error: Invalid repository format."
    echo "Usage: bash cleaner.sh owner/repository"
    exit 1
fi

if ! command -v gh >/dev/null 2>&1; then
    echo "Error: GitHub CLI (gh) is not installed."
    exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
    echo "Error: jq is not installed."
    exit 1
fi

if [[ -z "${GH_TOKEN:-}" ]]; then
    echo "Error: GH_TOKEN is not configured."
    exit 1
fi

echo "======================================"
echo "Repository: $repository_full_name"
echo "Policy: Keep latest 10 runs"
echo "Policy: Delete runs older than 7 days"
echo "======================================"

# Fetch workflows and fail explicitly if the GitHub API request fails.
if ! workflows_json=$(gh api "repos/${repository_full_name}/actions/workflows"); then
    echo "Error: Failed to fetch workflows."
    exit 1
fi

# Validate the response before attempting to iterate over workflows.
if ! jq -e '.workflows | type == "array"' <<< "$workflows_json" >/dev/null; then
    echo "Error: Invalid GitHub API response: expected a workflows array."
    exit 1
fi

workflow_count=$(jq '.workflows | length' <<< "$workflows_json")

if [[ "$workflow_count" -eq 0 ]]; then
    echo "No workflows found."
    exit 0
fi

# Calculate the retention cutoff in UTC.
cutoff_date=$(date -u -d "7 days ago" +"%Y-%m-%dT%H:%M:%SZ")

echo "Found $workflow_count workflows."
echo "Cutoff: $cutoff_date"

# Process active workflows only. Use workflow IDs to avoid filename ambiguity.
while IFS=$'\t' read -r workflow_id workflow_path; do
    [[ -z "$workflow_id" ]] && continue

    workflow_filename=$(basename "$workflow_path")

    echo ""
    echo "Checking: $workflow_filename (ID: $workflow_id)"

    if ! runs_json=$(gh run list \
        --repo "$repository_full_name" \
        --workflow "$workflow_id" \
        --limit 500 \
        --json databaseId,conclusion,createdAt); then
        echo "Error: Failed to fetch runs for $workflow_filename."
        exit 1
    fi

    if ! jq -e 'type == "array"' <<< "$runs_json" >/dev/null; then
        echo "Error: Invalid workflow runs response."
        exit 1
    fi

    # Preserve the 10 newest runs regardless of age.
    # Delete only completed runs older than the 7-day retention window.
    run_ids=$(jq -r --arg cutoff "$cutoff_date" '
        to_entries[]
        | select(.key >= 10)
        | select(.value.conclusion != null)
        | select(.value.createdAt < $cutoff)
        | .value.databaseId
    ' <<< "$runs_json")

    if [[ -z "$run_ids" ]]; then
        echo "No expired runs to delete."
        continue
    fi

    while IFS= read -r run_id; do
        [[ -z "$run_id" ]] && continue

        echo "Deleting workflow run: $run_id"

        gh run delete "$run_id" \
            --repo "$repository_full_name"
    done <<< "$run_ids"

done < <(
    jq -r '
        .workflows[]
        | select(.state == "active")
        | [.id, .path]
        | @tsv
    ' <<< "$workflows_json"
)

echo ""
echo "======================================"
echo "Cleanup completed successfully."
echo "======================================"
