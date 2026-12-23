#!/bin/bash
# Called only from the default branch. Never run downloaded code in this write job.
set -euo pipefail
version=$(python3 shared-dxmt/update.py release)
if git diff --quiet -- shared-dxmt/sources.tsv shared-dxmt/version; then
    echo "The stable DXMT pin ($version) is current." >> "$GITHUB_STEP_SUMMARY"
    exit 0
fi
[[ $version =~ ^[0-9]+[.][0-9]+([.][0-9]+)?-r1$ ]]
branch="updates/dxmt-$version"
repo=$GITHUB_REPOSITORY
url="$GITHUB_SERVER_URL/$repo"
compare="$url/compare/main...$branch?quick_pull=1"
title="Update shared DXMT to $version"
existing=$(gh pr list --repo "$repo" --base main --head "$branch" --state all --json url --jq '.[0].url // empty')
if [[ -n $existing ]]; then
    echo "Already proposed in $existing." >> "$GITHUB_STEP_SUMMARY"
    exit 0
fi

# Leave any maintainer edits on the proposal branch alone.
remote=$(git ls-remote --heads origin "refs/heads/$branch")
if [[ -z $remote ]]; then
    git config user.name 'github-actions[bot]'
    git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
    git add -- shared-dxmt/version shared-dxmt/sources.tsv
    git commit -m "$title" -- shared-dxmt/version shared-dxmt/sources.tsv
    git push origin "HEAD:refs/heads/$branch"
    echo "recipe=$(git rev-parse HEAD)" >> "$GITHUB_OUTPUT"
fi

echo "[Review the proposed pins]($compare)" >> "$GITHUB_STEP_SUMMARY"
body="Refresh the stable DXMT source and pinned headers from https://github.com/3Shain/dxmt/releases/tag/v${version%-r1}.

Review the patch series and test both Wine engines. Merging this change does not publish a release or change the app catalog.

[Build and patch checks]($url/actions/runs/$GITHUB_RUN_ID)"
if pr=$(gh pr create --repo "$repo" --base main --head "$branch" --title "$title" --body "$body" 2>&1); then
    echo "$pr" >> "$GITHUB_STEP_SUMMARY"
elif [[ $pr == *"not permitted to create or approve pull requests"* || $pr == *"Resource not accessible by integration"* ]]; then
    echo "::warning::GitHub blocked automatic PR creation. Open the prepared PR at $compare"
else
    echo "$pr" >&2
    exit 1
fi
