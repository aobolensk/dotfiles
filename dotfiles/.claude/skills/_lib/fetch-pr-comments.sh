#!/usr/bin/env bash
# Fetch all three PR comment sources for the given PR number (or current
# branch's PR if omitted) and print them as newline-delimited JSON, one
# object per comment, each tagged with a "source" field:
#   inline  - repos/{owner}/{repo}/pulls/{number}/comments   (file/line review comments)
#   review  - repos/{owner}/{repo}/pulls/{number}/reviews     (review-level summary bodies)
#   issue   - repos/{owner}/{repo}/issues/{number}/comments   (general PR conversation comments)
# Inline comments carry "is_resolved" from their review thread, others null.
set -euo pipefail

pr="${1:-}"
[ -n "$pr" ] || pr=$(bash "$(dirname "$0")/find-pr.sh")

# REST omits thread resolution, only GraphQL reviewThreads exposes it.
# shellcheck disable=SC2016
resolved=$(gh api graphql --paginate -F owner='{owner}' -F repo='{repo}' -F pr="$pr" -f query='
query($owner: String!, $repo: String!, $pr: Int!, $endCursor: String) {
  repository(owner: $owner, name: $repo) {
    pullRequest(number: $pr) {
      reviewThreads(first: 100, after: $endCursor) {
        pageInfo { hasNextPage endCursor }
        nodes { isResolved comments(first: 100) { nodes { databaseId } } }
      }
    }
  }
}' --jq '.data.repository.pullRequest.reviewThreads.nodes[]
    | .isResolved as $r | .comments.nodes[] | {(.databaseId | tostring): $r}' |
    jq -s 'add // {}')

gh api "repos/{owner}/{repo}/pulls/$pr/comments" --paginate \
    --jq '.[] | . + {source: "inline"}' |
    jq -c --argjson resolved "$resolved" '. + {is_resolved: $resolved[.id | tostring]}'
gh api "repos/{owner}/{repo}/pulls/$pr/reviews" --paginate \
    --jq '.[] | . + {source: "review", is_resolved: null}'
gh api "repos/{owner}/{repo}/issues/$pr/comments" --paginate \
    --jq '.[] | . + {source: "issue", is_resolved: null}'
