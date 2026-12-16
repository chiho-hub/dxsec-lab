#!/usr/bin/env bash
# deploy.yml で使っているアクションの、タグに対応するコミットの識別子を調べて表示します
cd "${DXSEC_DIR:-$HOME/environment/dxsec-lab}"
grep -ho 'uses: [^ ]*@v[0-9.]*' .github/workflows/*.yml | sort -u | while read -r _ ref; do
  action="${ref%@*}"; tag="${ref#*@}"
  # github/codeql-action/init のようにフォルダを含むものは、先頭の2つ（持ち主/リポジトリ）で調べる
  repo=$(cut -d/ -f1,2 <<<"$action")
  sha=$(gh api "repos/$repo/commits/$tag" --jq .sha 2>/dev/null) || sha=""
  [ -n "$sha" ] || sha="取得できません"
  echo "$ref  →  uses: $action@$sha # $tag"
done
