#!/usr/bin/env python3
"""Grype の結果から、KEV と EPSS の情報を付けた表（CSV）を作ります（演習4の手順3）

使い方：
  grype sbom:sbom.cdx.json -o json --file grype.json
  python3 enrich.py grype.json > 判定の材料.csv

KEV（CISA）と EPSS（FIRST）の情報は、Grype の脆弱性のデータベースに含まれているものを使います。
ネットワークは使いません。
"""
import csv
import json
import sys


def cvss_score(meta):
    """CVSS の基本値のうち、いちばん新しい版のものを返します"""
    best = ("", "")
    for c in meta.get("cvss") or []:
        score = (c.get("metrics") or {}).get("baseScore")
        if score is not None and c.get("version", "") >= best[0]:
            best = (c.get("version", ""), score)
    return best[1]


def main(path):
    with open(path, encoding="utf-8") as f:
        doc = json.load(f)
    rows = {}
    for m in doc.get("matches", []):
        v = m["vulnerability"]
        metas = [v] + (m.get("relatedVulnerabilities") or [])
        cve = next((x["id"] for x in metas if x.get("id", "").startswith("CVE-")), v["id"])
        kev = next((k for x in metas for k in (x.get("knownExploited") or [])), None)
        epss = next((e for x in metas for e in (x.get("epss") or [])), None)
        score = next((s for s in (cvss_score(x) for x in metas) if s != ""), "")
        name, ver = m["artifact"]["name"], m["artifact"].get("version", "")
        fixed = ", ".join((v.get("fix") or {}).get("versions") or [])
        key = (name, ver, cve)
        if key in rows:
            continue
        rows[key] = {
            "OSS": name, "バージョン": ver, "脆弱性の番号": cve, "CVSS": score,
            "KEVに載っているか": f"はい（{kev.get('dateAdded', '')}）" if kev else "いいえ",
            "EPSS": epss["epss"] if epss else "",
            "EPSSの順位（百分位）": epss["percentile"] if epss else "",
            "直ったバージョン": fixed,
            "概要": (next((x.get("description") for x in metas if x.get("description")), "") or "")[:80],
        }
    out = sorted(rows.values(), key=lambda r: (r["KEVに載っているか"] == "いいえ", -float(r["EPSS"] or 0)))
    cols = ["OSS", "バージョン", "脆弱性の番号", "CVSS", "KEVに載っているか", "EPSS", "EPSSの順位（百分位）", "直ったバージョン", "概要"]
    w = csv.DictWriter(sys.stdout, fieldnames=cols, extrasaction="ignore")
    w.writeheader()
    w.writerows(out)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
