#!/usr/bin/env bash
# 演習4：OSSを古いバージョンにしたアプリを、try/old-deps のブランチからステージングだけに出し、
#        同じ中身で SBOM の作成、照合、KEV と EPSS の付与まで行います
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
L=~/environment/dxsec-lab
W=~/environment/sbom-work
E=$L/exercises/07-sbom
cd "$L"
[ -f .github/workflows/deploy.yml ] || { echo "deploy.yml がありません。第6コマの演習3を先に終えてください"; exit 1; }

echo "== 1 OSSを古いバージョンにして、ステージングだけに出します（try/old-deps のブランチ）"
git switch main -q && git pull -q
git switch -C try/old-deps -q
# app/requirements.txt の中で、古いバージョンの一覧にあるOSSだけを置き換えます（ほかのOSSはそのまま）
python3 - "$E/sample/requirements-old.txt" app/requirements.txt <<'PY'
import re, sys
old = {}
for line in open(sys.argv[1], encoding="utf-8"):
    line = line.split("#")[0].strip()
    if "==" in line:
        name, ver = line.split("==")
        old[name.lower()] = line
out, seen = [], set()
for line in open(sys.argv[2], encoding="utf-8"):
    name = re.split(r"[=<>!~\[; ]", line.strip(), maxsplit=1)[0].lower()
    if name in old:
        out.append(old[name] + "\n"); seen.add(name)
    else:
        out.append(line)
for name, line in old.items():
    if name not in seen:
        out.append(line + "\n")
open(sys.argv[2], "w", encoding="utf-8").writelines(out)
PY
# 使われない古い log4j（Log4Shell を含む版）を、イメージの中に置くだけ置きます。
# このアプリは Python なので Java は入っておらず、この jar が実行されることはありません。
# Maven Central の公開物を取り、指紋（SHA-256）が合うかを確かめてから置きます。
J=app/unused-java/log4j-core-2.14.1.jar
mkdir -p app/unused-java
curl -fsSL -o "$J" https://repo1.maven.org/maven2/org/apache/logging/log4j/log4j-core/2.14.1/log4j-core-2.14.1.jar
echo "ade7402a70667a727635d5c4c29495f4ff96f061f12539763f6f123973b465b0  $J" | sha256sum -c --quiet -   || { rm -f "$J"; echo "log4j の jar の指紋が合いません。講師に声をかけてください"; exit 1; }
cp "$E/sample/unused-java-README.md" app/unused-java/README.md
git add app/requirements.txt app/unused-java
git commit -q -m "演習4：OSSを古いバージョンにして、ステージングで調べる" || true
git push -q -u origin try/old-deps --force
echo "   GitHub の Actions で deploy が動き始めます。本番（production）の段階は飛ばされます"

echo "== 2 SBOM を作ります（Syft）"
rm -rf "$W" && cp -r "$L/app" "$W"
cp "$E/判定シート.csv" "$E/vex-example.json" "$E/指示文.txt" "$W/"
cd "$W"
syft dir:. -o cyclonedx-json=sbom.cdx.json -o table
echo "== 3 脆弱性の情報と照らし合わせます（Grype。EPSS と KEV の列も出ます）"
grype sbom:sbom.cdx.json -o json --file grype.json
grype sbom:sbom.cdx.json -o table
echo "== 4 判定の材料を表にまとめます"
python3 "$E/enrich.py" grype.json > 判定の材料.csv
echo
STG_URL=""
[ -f ~/environment/.dxsec/cd.env ] && STG_URL=$(sed -n 's/^STG_URL=//p' ~/environment/.dxsec/cd.env)
echo "できました。左のファイルの一覧で sbom-work を開き、判定の材料.csv と 判定シート.csv を見てください"
echo "ステージングのURL：${STG_URL:-受講者カードを見てください}"
cd "$L" && git switch main -q
