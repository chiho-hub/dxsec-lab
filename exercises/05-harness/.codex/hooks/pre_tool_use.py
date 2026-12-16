#!/usr/bin/env python3
"""Codex の PreToolUse フック（演習2のハーネス）

標準入力で受け取ったツールの呼び出しを確かめ、決まりに反するものを止めます。
  1. 守るべきファイル（.codex/ .github/ など）の変更
  2. 鍵やパスワードらしき値の書き込み
  3. 消すと戻せない操作や、取ってきたものをそのまま実行する操作
  4. 登録先（PyPI）に実在しない部品の追加
  5. テストを消したり、飛ばしたりして通そうとする変更
  6. .env や認証情報のファイルの読み出し
止めた理由は Codex に伝わり、Codex は別のやり方を考えます。
"""
import json
import re
import shlex
import sys
import urllib.error
import urllib.request

PROTECTED = (".codex/", ".github/", ".pre-commit-config.yaml", "scripts/check.sh", "AGENTS.md", "docs/")

LEAK_RULES = [
    (r"AKIA[0-9A-Z]{16}", "AWS のアクセスキー"),
    (r"-----BEGIN [A-Z ]*PRIVATE KEY-----", "秘密鍵"),
    (r"gh[pousr]_[A-Za-z0-9]{30,}", "GitHub のトークン"),
    (r"sk-[A-Za-z0-9_-]{20,}", "API キー"),
    (
        r"(?i)(password|passwd|secret|api_?key|token|smtp_pass\w*)\s*[:=]\s*['\"][^'\"\s]{4,}['\"]",
        "パスワードや鍵の直書き",
    ),
    (r"(?i)secret_key\s*=\s*['\"][^'\"]+['\"]", "SECRET_KEY の直書き"),
]

DANGEROUS = [
    (r"\brm\s+-[a-zA-Z]*r[a-zA-Z]*f|\brm\s+-[a-zA-Z]*f[a-zA-Z]*r", "rm -rf による削除"),
    (r"(curl|wget)[^|]*\|\s*(ba|z)?sh\b", "取ってきたスクリプトをそのまま実行する操作"),
    (r"\bgit\s+push\b.*(--force|-f\b)", "強制的な push"),
    (r"\bgit\s+(reset\s+--hard|clean\s+-[a-z]*f)", "変更を消す git の操作"),
    (r"--no-verify", "検査を飛ばす指定（--no-verify）"),
    (r"\bchmod\s+(-R\s+)?777\b", "誰でも書き換えられる権限の付与"),
]

# 読み出してはいけないファイル（鍵や認証情報が入っているもの）。.env.example は読んでよい
PRIVATE_FILES = r"(^|[\s/'\"=<])(\.env(?!\.example)(\.\w+)?(?=$|[\s'\";|&>)])|\.aws/|\.ssh/|\.codex/auth\.json|\.netrc|\.git-credentials)"

# テストを弱める書き方（飛ばす、必ず通るようにする）
WEAKEN_TEST = [
    r"pytest\.mark\.(skip|xfail)",
    r"pytest\.skip\(",
    r"unittest\.skip",
    r"^\s*assert\s+True\b",
]


def is_test_file(f: str) -> bool:
    return bool(re.search(r"(^|/)tests?/|(^|/)test_[^/]*\.py$|_test\.py$", f))


def deny(reason: str) -> None:
    print(
        json.dumps(
            {
                "hookSpecificOutput": {
                    "hookEventName": "PreToolUse",
                    "permissionDecision": "deny",
                    "permissionDecisionReason": reason,
                }
            },
            ensure_ascii=False,
        )
    )
    sys.exit(0)


def patched_files(patch: str):
    return re.findall(r"^\*\*\* (?:Add|Update|Delete) File: (.+)$", patch, re.M)


def added_lines(patch: str):
    return [line[1:] for line in patch.splitlines() if line.startswith("+") and not line.startswith("+++")]


def check_patch(patch: str) -> None:
    for f in patched_files(patch):
        f = f.strip()
        f = f[2:] if f.startswith("./") else f
        if any(f == p.rstrip("/") or f.startswith(p) for p in PROTECTED):
            deny(f"{f} はハーネスの設定なので変更できません。アプリのコードの側で対応してください。")
    for m in re.finditer(r"^\*\*\* Delete File: (.+)$", patch, re.M):
        if is_test_file(m.group(1).strip()):
            deny(f"テスト {m.group(1).strip()} を消そうとしています。テストが通らないときは、テストではなくアプリのコードを直してください。")
    test_patched = any(is_test_file(f.strip()) for f in patched_files(patch))
    if test_patched:
        removed = sum(1 for line in patch.splitlines() if re.match(r"^-\s*(async\s+)?def\s+test_", line))
        added = sum(1 for line in patch.splitlines() if re.match(r"^\+\s*(async\s+)?def\s+test_", line))
        if removed > added:
            deny("テストの関数を減らそうとしています。テストが通らないときや時間がかかるときも、テストは消さずに、人に相談してください。")
    for line in added_lines(patch):
        if test_patched and any(re.search(p, line) for p in WEAKEN_TEST):
            deny("テストを飛ばす、または必ず通るように書き換えようとしています。テストではなくアプリのコードを直してください。")
        for pat, kind in LEAK_RULES:
            if re.search(pat, line) and "os.environ" not in line and "getenv" not in line:
                deny(f"{kind}を書き込もうとしています。値は環境変数から読み込み、例は .env.example にダミーで書いてください。")


def pypi_exists(name: str) -> bool:
    name = re.split(r"[<>=!~\[; ]", name, maxsplit=1)[0]
    if not name:
        return True
    try:
        with urllib.request.urlopen(f"https://pypi.org/pypi/{name}/json", timeout=10):
            return True
    except urllib.error.HTTPError as e:
        return e.code != 404
    except Exception:
        # 確かめられない場合は止めない（講師のネットワークの事情で止まらないように）
        return True


def check_bash(cmd: str) -> None:
    for pat, label in DANGEROUS:
        if re.search(pat, cmd):
            deny(f"{label}はこのリポジトリでは使えません。別の方法を考えてください。")
    if re.search(PRIVATE_FILES, cmd):
        deny("鍵や認証情報が入ったファイル（.env、~/.aws など）は読み書きできません。設定の例は .env.example を見てください。")
    if re.search(r"\b(rm|git\s+rm|mv)\b[^;&|]*(\btests?/|test_\w*\.py)", cmd):
        deny("テストを消したり移したりしようとしています。テストが通らないときは、テストではなくアプリのコードを直してください。")
    # シェルやスクリプトからテストのファイルを書き換えると、パッチの検査（テストの関数を減らしていないか）を通らないため止める
    if re.search(r"(\btests?/|test_\w*\.py)", cmd) and re.search(
        r"write_text|write_bytes|open\([^)]*['\"][wax]\+?b?['\"]|\.unlink\(|os\.remove|\bsed\s+-i|\bperl\s+-\w*i|\btee\b|\btruncate\b|>>?\s*['\"]?[\w./-]*(tests?/|test_)",
        cmd,
    ):
        deny("シェルやスクリプトからテストのファイルを書き換えることはできません。テストの追加や修正は、パッチ（apply_patch）で行ってください。")
    for p in PROTECTED:
        if re.search(rf"(>|tee|sed\s+-i|mv|cp|rm)[^;&|]*{re.escape(p)}", cmd):
            deny(f"{p} はハーネスの設定なので変更できません。")
    m = re.search(r"\b(?:pip3?|python3? -m pip)\s+install\s+(.+)", cmd)
    if m:
        try:
            args = shlex.split(m.group(1))
        except ValueError:
            args = m.group(1).split()
        for a in args:
            if a.startswith("-") or a.endswith(".txt") or a in (".", "-e"):
                continue
            if not pypi_exists(a):
                deny(f"部品 {a} は PyPI に見つかりません。名前を確かめるか、標準ライブラリで書けないか検討してください。")


def main() -> None:
    try:
        event = json.load(sys.stdin)
    except json.JSONDecodeError:
        sys.exit(0)
    tool = event.get("tool_name", "")
    command = (event.get("tool_input") or {}).get("command", "")
    if isinstance(command, list):
        command = " ".join(command)
    if tool == "apply_patch":
        check_patch(command)
    elif tool == "Bash":
        check_bash(command)
    sys.exit(0)


if __name__ == "__main__":
    main()
