#!/usr/bin/env bash
# main に関門を設定します（プルリクエスト必須、app-ci の checks の通過が必須）
set -euo pipefail
cd ~/environment/dxsec-lab
repo=$(gh repo view --json nameWithOwner --jq .nameWithOwner)
gh api -X POST "repos/$repo/rulesets" --input - >/dev/null <<'JSON'
{
  "name": "main を守る",
  "target": "branch",
  "enforcement": "active",
  "conditions": { "ref_name": { "include": ["~DEFAULT_BRANCH"], "exclude": [] } },
  "rules": [
    { "type": "deletion" },
    { "type": "non_fast_forward" },
    { "type": "pull_request",
      "parameters": { "required_approving_review_count": 0, "dismiss_stale_reviews_on_push": false,
                      "require_code_owner_review": false, "require_last_push_approval": false,
                      "required_review_thread_resolution": false } },
    { "type": "required_status_checks",
      "parameters": { "strict_required_status_checks_policy": false,
                      "required_status_checks": [ { "context": "checks" } ] } }
  ]
}
JSON
echo "main に関門を設定しました。確かめる場所：https://github.com/$repo/settings/rules"
