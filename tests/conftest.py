"""テストの結果を、日本語の表にまとめて表示します

GitHub Actions で動いたときは、実行の結果の画面（Summary）に表を出し、
食い違った行を、画面の上の注記（エラーの表示）にも出します。
"""
import os

結果の一覧 = []


def pytest_runtest_logreport(report):
    if report.when != "call":
        return
    p = dict(report.user_properties)
    if "点数" in p:
        結果の一覧.append((p["点数"], p["期待"], p["実際"], report.passed))


def _表():
    行 = ["| 点数 | 期待する判定 | 実際の判定 | 結果 |", "|---:|---|---|---|"]
    for 点数, 期待, 実際, 通った in 結果の一覧:
        行.append(f"| {点数} | {期待} | {実際} | {'✅ 期待どおり' if 通った else '❌ 食い違い'} |")
    return 行


def pytest_terminal_summary(terminalreporter):
    if not 結果の一覧:
        return
    w = terminalreporter.write_line
    w("")
    w("== 合否の期待と実際の判定 ==")
    for 一行 in _表():
        w(一行)
    if os.environ.get("GITHUB_ACTIONS") == "true":
        for 点数, 期待, 実際, 通った in 結果の一覧:
            if not 通った:
                w(f"::error title=期待と食い違いました::{点数}点は「{期待}」のはずが、「{実際}」と判定されました")
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        食い違い = sum(1 for *_, 通った in 結果の一覧 if not 通った)
        見出し = "## 合否の判定のテスト：" + ("すべて期待どおりでした" if 食い違い == 0 else f"{食い違い}件が期待と食い違いました")
        with open(path, "a", encoding="utf-8") as f:
            f.write("\n".join([見出し, ""] + _表()) + "\n")
