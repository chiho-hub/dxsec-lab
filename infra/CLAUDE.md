# CLAUDE.md（演習環境の構築を Claude Code に任せるときの決まり）

このフォルダは、講義「DXとセキュリティ」の演習環境を AWS に作るためのものです。手順は `README.md` にあります。

## 進め方

- 最初に `scripts/00-preflight.sh` を実行し、接続先のアカウントとリージョンを講師に見せて、正しいかを確かめてもらう
- スクリプトは `README.md` の順に、1つずつ実行する。実行の前に、何が作られ・消され、費用がかかるかを一言で伝え、了承を得る
- スクリプトの `confirm` は、講師の了承を得てから `-y` を付けて実行してよい
- エラーが出たら、そこで止めて原因を調べる。`aws <サービス> <操作> help` で CLI の仕様を確かめてから直す
- スクリプトやテンプレートを直したら、何をなぜ直したかを `CHANGES.md` に書き足す

## してはいけないこと

- AWS のアクセスキー、受講者カードのパスワード、`~/.codex/auth.json` の中身を、画面に出したり、ほかのファイルに写したりしない
- `out/` の中身を Git に入れない
- `90-teardown.sh`、`80-cd-down.sh`、`aws ... delete-*` は、講師がはっきり頼んだときだけ実行する
- IAM の権限を `*` に広げて問題を回避しない。足りない操作だけを足す
- 受講者の GitHub のリポジトリを操作しない（講師のテンプレートのリポジトリだけを扱う）

## 確かめてから進める点

新しいサービスや道具を使っているため、次の点は実際の出力を見てから先に進めてください。

- `aws ecs describe-express-gateway-service` の出力で、URL が `service.activeConfigurations[0].ingressPaths[0].endpoint` にあるか
- `aws ecs list-services --cluster dxsec` で Express Mode のサービスが一覧に出るか
- `setup/versions.env` の各道具の版が取得できるか（できなければ、各道具のリリースのページで確かめて更新する）
