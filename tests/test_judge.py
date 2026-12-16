"""合否の判定が、表（合否の期待.csv）のとおりになるかを確かめるテスト

表の1行が、テストの1件です。「この点数なら、こう判定されるはず」という期待を、
表に1行足すだけでテストを増やせます。
"""
import csv
from pathlib import Path

import pytest

from grading.rule import judge

表 = Path(__file__).with_name("合否の期待.csv")

with 表.open(encoding="utf-8", newline="") as f:
    期待の一覧 = [(int(行["点数"]), 行["期待する判定"].strip()) for 行 in csv.DictReader(f)]


@pytest.mark.parametrize(
    "点数, 期待",
    期待の一覧,
    ids=[f"{点数}点は{期待}" for 点数, 期待 in 期待の一覧],
)
def test_合否の判定(点数, 期待, record_property):
    実際 = judge(点数)
    record_property("点数", 点数)
    record_property("期待", 期待)
    record_property("実際", 実際)
    assert 実際 == 期待, f"{点数}点は「{期待}」のはずが、「{実際}」と判定されました"
