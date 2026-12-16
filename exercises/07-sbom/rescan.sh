#!/usr/bin/env bash
# 演習4の手順6：try/old-deps の今の中身で、SBOM と Grype の結果を作り直します
set -euo pipefail
export PATH="$HOME/.local/bin:$PATH"
L=~/environment/dxsec-lab
W=~/environment/sbom-work/rescan
rm -rf "$W" && mkdir -p "$W" && cp -r "$L/app/." "$W/"
cd "$W"
syft dir:. -o cyclonedx-json=sbom.cdx.json -q
grype sbom:sbom.cdx.json -o json --file grype.json -q
python3 "$L/exercises/07-sbom/enrich.py" grype.json > 判定の材料.csv
grype sbom:sbom.cdx.json -o table -q
echo "作り直しました：sbom-work/rescan/判定の材料.csv"
