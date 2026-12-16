"""第2コマの配布資料「KEV の一覧」を、CISA の KEV のカタログから作ります（講師用）。

使い方:
    curl -s -o kev.json https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json
    python make_list.py kev.json 2026-11-09 > KEVの一覧.md

2つ目の引数の日付より後に追加されたものを載せます。概要と対処は、カタログの英文のままです。
国内の注意喚起の欄は、講師が JPCERT/CC と IPA の公表を見て書き足します。
"""
import json
import sys


def first_sentence(text):
    """推奨される対処は定型の長い文が続くため、最初の文だけを載せます。"""
    text = " ".join(str(text).split())
    for mark in (", ensuring", ". "):
        if mark in text:
            text = text.split(mark)[0]
    return text.rstrip(".") + "."


def cell(text):
    return " ".join(str(text).split()).replace("|", "／")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    path, since = sys.argv[1], sys.argv[2]
    with open(path, encoding="utf-8") as f:
        catalog = json.load(f)
    items = sorted(
        (v for v in catalog["vulnerabilities"] if v["dateAdded"] >= since),
        key=lambda v: (v["dateAdded"], v["cveID"]),
    )
    print("# KEV の一覧（第2コマの配布資料）\n")
    print(f"CISA の KEV のカタログ（版 {catalog['catalogVersion']}）から、{since} 以降に追加された {len(items)} 件を並べています。")
    print("概要と推奨される対処は、カタログの英文のままです（対処は最初の文だけを載せています）。番号は、判定シートに書くときに使います。\n")
    print("| 番号 | CVE番号 | 製品ベンダー・製品 | 概要 | KEV追加日 | ランサムウェアでの悪用 | 推奨される対処 | 国内の注意喚起 |")
    print("|---|---|---|---|---|---|---|---|")
    for n, v in enumerate(items, 1):
        ransom = "あり" if v.get("knownRansomwareCampaignUse") == "Known" else "不明"
        print(
            f"| {n} | {v['cveID']} | {cell(v['vendorProject'])} / {cell(v['product'])} | "
            f"{cell(v['shortDescription'])} | {v['dateAdded']} | {ransom} | {cell(first_sentence(v['requiredAction']))} | 要確認 |"
        )


if __name__ == "__main__":
    main()
