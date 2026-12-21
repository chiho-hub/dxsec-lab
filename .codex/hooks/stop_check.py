#!/usr/bin/env python3
"""Codex の Stop フック（演習2のハーネス）

Codex が作業を終えようとしたときに scripts/check.sh を実行し、
失敗していれば、その結果を渡して作業を続けさせます。
同じ作業の中で続けさせるのは3回までにします（直せないまま回り続けないように）。
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

MAX_RETRY = 3


def main() -> None:
    try:
        event = json.load(sys.stdin)
    except json.JSONDecodeError:
        event = {}
    root = subprocess.run(["git", "rev-parse", "--show-toplevel"], capture_output=True, text=True).stdout.strip()
    if not root or not (Path(root) / "app").exists():
        sys.exit(0)

    counter = Path(tempfile.gettempdir()) / f"dxsec-stop-{event.get('session_id', 'x')}-{event.get('turn_id', 'x')}"
    n = int(counter.read_text()) if counter.exists() else 0
    if n >= MAX_RETRY:
        sys.exit(0)

    r = subprocess.run(["bash", "scripts/check.sh"], cwd=root, capture_output=True, text=True)
    if r.returncode == 0:
        sys.exit(0)
    counter.write_text(str(n + 1))
    tail = "\n".join((r.stdout + r.stderr).strip().splitlines()[-30:])
    print(
        json.dumps(
            {
                "decision": "block",
                "reason": "scripts/check.sh の検査に失敗しています。次の結果を読んで直してください。"
                "検査の設定は変えずに、アプリの側で直してください。\n\n" + tail,
            },
            ensure_ascii=False,
        )
    )
    sys.exit(0)


if __name__ == "__main__":
    main()
