# 講師用　演習環境の構築手順書

「DXとセキュリティ」の演習環境を、AWS と GitHub に用意するための手順です。
受講者10名と講師1名（通し確認用の `t00`）を想定しています。

Claude Code に任せる場合は、このフォルダで Claude Code を起動し、「README.md と CLAUDE.md に沿って、通し確認まで進めて」と頼んでください。
作成と削除の前には、必ず確認を求めるようにしてあります。

## 全体の構成

| 置き場所 | 作るもの | 作るスクリプト | いつ |
|---|---|---|---|
| AWS（共通） | GitHub の OIDC の接続先、ECS の役割とクラスター、受講者のグループ、予算の通知 | `10-shared.sh` | 1週間前 |
| AWS（受講者ごと） | IAM ユーザーと受講者カード | `20-users.sh` | 1週間前 |
| AWS（受講者ごと） | Cloud9 の環境（t3.large、30分で自動停止） | `30-cloud9.sh` | 1週間前 |
| AWS（受講者ごと） | Cloud9 のディスクを 30GB に広げる | `31-cloud9-disk.sh` | 1週間前 |
| AWS（受講者ごと） | Cloud9 に道具と `start.sh` を前もって入れる | `35-cloud9-prepare.sh` | 前日 |
| AWS（受講者ごと） | ECS Express Mode のステージングと本番、ECR、配置の役割、SECRET_KEY | `40-cd-up.sh` | 2日目の朝 |
| AWS（アカウント） | Inspector による ECR の検査 | `50-scan-on.sh` | 2日目の朝 |
| GitHub（講師） | 演習用リポジトリのテンプレート | 手作業（下記） | 2週間前 |
| GitHub（受講者） | アカウントと、テンプレートから作る自分のリポジトリ | 受講者が第1コマで作る | 1日目 |

片付けは `80-cd-down.sh`（2日目の終わり）、`51-scan-off.sh`（2日目の終わり）、`90-teardown.sh`（講義のあと）です。
状態の確認は `60-status.sh` でいつでもできます（何も変えません）。

## 事前に必要なもの

- **AWS アカウント**：Cloud9 を使ったことがあるアカウント（新規の利用者は Cloud9 を使えません）
- **AWS CLI v2**：ECS Express Mode に対応した新しい版（`00-preflight.sh` で確かめます）
- **AWS の認証**：管理者に近い権限のプロファイル。IAM Identity Center（`aws configure sso`）か、期限付きの認証情報を使ってください
  - 鍵をチャットやファイルに貼り付けないでください。Claude Code には、プロファイル名だけを伝えれば十分です
  - 長期のアクセスキーを使う場合は、講義が終わったら無効にしてください
- **Codex**：ChatGPT のワークスペースの管理者に、Codex CLI の「デバイスコードでのログイン」を有効にしてもらう（Cloud9 にはブラウザがないため）
- **受講者の事前の準備**：ありません。GitHub のアカウントは第1コマで作ってもらい、ユーザー名をその場で集めます（個人のメールアドレスが必要なので、当日に使えるものを持ってきてもらうよう案内しておくと安心です）

## 手順

### 2週間前：テンプレートのリポジトリを公開する

```bash
cd dxsec-lab
gh repo create dxsec-lab --public --source . --push
gh api -X PATCH repos/{owner}/dxsec-lab -f is_template=true
```

受講者には、このリポジトリのURLを伝えます。

### 1週間前：AWS の共通部分、受講者、Cloud9 を作る

```bash
cd infra
cp config.env.example config.env        # 値を入れる
cp students.csv.example students.csv    # id と名前を入れる。GitHub のユーザー名は講師の t00 だけ先に入れ、受講者の分は1日目に入れる
bash scripts/00-preflight.sh
bash scripts/10-shared.sh
bash scripts/20-users.sh
bash scripts/30-cloud9.sh
# 数分後、インスタンスができてから
bash scripts/31-cloud9-disk.sh
```

`out/cards/` に受講者カードができます。**初回のパスワードを含むため、印刷して当日手渡しし、ファイルは講義のあとに消してください。**

### 1週間前：講師の `t00` で通し確認をする

受講者と同じ手順で、すべての演習を一通り行います。特に次の点は、実際に動かして確かめてください。

| 確かめること | 理由 |
|---|---|
| Cloud9 で `setup/cloud9-setup.sh` が最後まで通る | 道具の版（`setup/versions.env`）が古い・取得できない場合があるため |
| `35-cloud9-prepare.sh` で、SSM 経由で道具が入る | Cloud9 のインスタンスの役割で Run Command が使えるかを確かめるため |
| `start.sh` で GitHub と Codex にログインでき、リポジトリが取れる | デバイスコードでのログインが、ワークスペースの設定で有効になっているかを確かめるため |
| `protect-main.sh` と `set-github.sh` が通る | GitHub の API（ルールセット、環境、変数）の権限を確かめるため |
| Cloud9 で Codex のサンドボックスが動き、フックが働く | Amazon Linux 2023 でのサンドボックスの動作を確かめるため |
| `40-cd-up.sh` で Express Mode のサービスができ、URL が開ける | 新しいサービスのため、CLI の出力の形が変わっている場合があるため |
| `deploy.yml` でステージングと本番に配置できる | 配置の役割の権限（`cfn/student.yaml`）が足りているかを確かめるため |
| Inspector の検査の結果がワークフローで読める | 検査の状態の値（`COMPLETE`／`ACTIVE`）を確かめるため |

確認が終わったら、`t00` の配置先は `80-cd-down.sh` で一度消して構いません。

### 前日

```bash
bash scripts/35-cloud9-prepare.sh
```

各 Cloud9 に Codex CLI と検査の道具を入れ、`~/environment/start.sh` を置きます。受講者は第3コマで、`コマンド集.md` の最初のコマンドを貼り付けるだけで準備が終わります。`CLOUD9_SSM_PREPARE=false` のときはこの手順を飛ばします（道具は、受講者がコマンドを貼り付けたときに入ります）。

### 1日目

- 朝：`60-status.sh` で Cloud9 の環境がすべてあることを確かめ、受講者カードを配る
- 第1コマ：受講者が GitHub のアカウントとリポジトリを作る。ユーザー名を受講者カードの欄に書いてもらい、回収する
- 1日目の終わり：集めたユーザー名を `students.csv` の `github_user` に入れ、`00-preflight.sh` で実在を確かめる

### 2日目の朝

```bash
bash scripts/40-cd-up.sh
bash scripts/50-scan-on.sh
```

- Security Hub をコンソールで有効にする
- `40-cd-up.sh` は、演習3の値を受講者カードに書き足し、同じ値を各 Cloud9 の `~/environment/.dxsec/cd.env` にも置きます。受講者は `set-github.sh` で GitHub に登録するので、値を手で打つ必要はありません

### 2日目の終わり

```bash
bash scripts/80-cd-down.sh
bash scripts/51-scan-off.sh
```

- Security Hub をコンソールで止める
- `60-status.sh` で、ロードバランサーが消えたことを確かめる

### 講義のあと

受講者に、自分のリポジトリで残したいものがないかを確かめてから実行します。

```bash
bash scripts/90-teardown.sh
```

## 費用の目安（受講者10名と講師1名）

| 項目 | 目安 | 費用を抑える工夫 |
|---|---|---|
| Cloud9（EC2 t3.large とディスク） | 60〜80ドル | 30分使わないと自動で止まる |
| ECS Express Mode（Fargate とロードバランサー） | 10〜20ドル | 2日目だけ動かす |
| Inspector と Security Hub | 20〜30ドル | 講義の期間だけ有効にする。コードの検査は講師のデモだけ |
| GitHub、Codex | 0円 | 無料プランと配布済みのアカウントを使う |

予算の通知（`BUDGET_LIMIT_USD`）の50%と80%で、メールが届きます。

## 第7コマの前に、アカウントの管理者に伝えること

演習4では、わざと古くした部品（pillow 10.0.0 と、使われない log4j-core 2.14.1 の jar）を入れたイメージを、受講者ごとに ECR に置き、ステージングで動かします。Inspector や Security Hub、アカウント全体を見ている検査の仕組みが、Log4Shell（CVE-2021-44228）や libwebp（CVE-2023-4863）を重大な所見として挙げます。教材としてわざと入れたものであることを、共有のアカウントを管理している人に前もって伝えておいてください。所見は、受講者が直した版を出すと消えます。

## うまくいかないとき

| 症状 | 見るところ |
|---|---|
| 受講者が Cloud9 を開けない | IAM ユーザーがグループに入っているか、環境の所有者がその利用者か |
| GitHub Actions で AWS に接続できない | `AWS_ROLE_ARN` の値、ジョブに `environment:` があるか、リポジトリ名が `dxsec-lab` か |
| 配置で権限が足りないと言われる | エラーに出た操作を `cfn/student.yaml` の DeployRole に足して `40-cd-up.sh` を再実行 |
| Express Mode のサービスが ACTIVE にならない | `out/logs/create-*.log`、ECS のコンソールのイベント |
