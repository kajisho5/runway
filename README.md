# runway

自作の Apple アプリ（iPhone / iPad / Apple Watch 同梱 / Apple TV / Vision Pro）を、**Mac なしで** GitHub Actions からビルドして TestFlight に送るための共通基盤。

方式は kajisho5/crosspoint で TestFlight 到達済みのものを汎用化したもの。

- **署名**：xcodebuild の自動署名 ＋ App Store Connect API キー。プロファイルは Apple 側で自動発行されるので、Watch や Widget などの同梱ターゲットも設定不要
- **証明書**：全アプリで 1 組を共有し、hanger に暗号化して置く。毎回新しい証明書が作られて Apple の上限に当たるのを防ぐ
- **送信**：App Store Connect API の Build Uploads。xcodebuild の upload は鍵を拒否した実績があるので使わない

| リポ | 役割 |
|---|---|
| `kajisho5/runway`（public） | 共通ワークフロー、証明書管理、Secrets 配布 |
| `kajisho5/hanger`（private） | 共有の署名用証明書（`signing/`）。apple-signing が書き込むので手で触らない |
| 各アプリのリポ | `templates/testflight.yml` をコピーして数行書き換えるだけ |

## 中身

```
.github/workflows/apple-testflight.yml  アプリ側から呼ぶ共通ワークフロー（ビルド → 署名 → TestFlight）
.github/workflows/apple-signing.yml     共有証明書の用意・確認（runway の Actions から手動実行）
.github/workflows/mac-notarize.yml      Mac 向けプラグイン/アプリのビルド → Developer ID 署名 → 公証 → dmg/zip
.github/workflows/windows-sign.yml      Windows の exe / msi を SignPath で署名（アプリ側から呼ぶ。承認は持ち主が SignPath の画面で押す）
.github/workflows/windows-check.yml     Windows の .bat / exe を実際に動かして、記録と画面写真を残す（アプリ側から呼ぶ。手動実行も可）
.github/workflows/sync-secrets.yml      runway の Secrets を repos.txt の全リポへコピー
.github/workflows/testflight-check.yml  「TestFlight に出ない」ときの点検と自動修正（runway の Actions から手動実行）
.github/workflows/selfcheck.yml         runway 自身の整合性チェック
scripts/asc.py                          App Store Connect API ツール（apple-testflight.yml / mac-notarize.yml に埋め込み済み）
.github/workflows/apple-bundle-id.yml   新しいアプリの Bundle ID を API で登録（runway の Actions から手動実行）
.github/workflows/apple-appstore.yml     App Store 公開の準備（説明文・価格・地域・年齢区分・写真・ビルド選択）と審査への提出（アプリ側から呼ぶ）
.github/workflows/apple-app-name.yml    アプリ記録の名前・Bundle ID の打ち間違いを直す（手動実行。Bundle ID はビルド送信前だけ）
scripts/embed.py                        asc.py を編集したら実行して埋め込みを更新する
scripts/sync-secrets.sh / .ps1          sync-secrets を PC から行う場合（gh CLI が必要）
repos.txt                               Secrets の配布先
templates/testflight.yml                iPhone 等のアプリ側に置くワークフローの雛形
templates/mac-plugin.yml                Mac 向けプラグイン（VST3 / AU）側に置くワークフローの雛形
templates/windows-sign.yml              Windows の署名をするアプリ側に置くワークフローの雛形
templates/windows-check.yml             Windows での動作確認をするアプリ側に置くワークフローの雛形
templates/windows/                      SignPath の artifact 設定の見本、Code signing policy の雛形
tools/untint/ + .github/workflows/tool-untint.yml  小さな Mac ツール「色戻し」（外部機器接続後の画面の黄ばみを再起動なしで戻す）。main に push すると署名・公証済み zip を作る
```

## Secrets

runway に登録して、sync-secrets で各アプリのリポへ配る。

| 名前 | 値 |
|---|---|
| `ASC_KEY_ID` | App Store Connect API キーの Key ID |
| `ASC_ISSUER_ID` | Issuer ID |
| `ASC_KEY_P8_BASE64` | `.p8` の中身（`-----BEGIN PRIVATE KEY-----` から `END` 行まで）。base64 でも可 |
| `APPLE_TEAM_ID` | Team ID |
| `MATCH_GIT_TOKEN` | hanger を読み書きできる Fine-grained PAT（Contents: Read and write）。名前は旧方式の名残 |
| `SYNC_TOKEN` | runway にだけ置く。配布用の Fine-grained PAT（All repositories / Secrets: Read and write） |
| `SIGNING_KEY_PASSWORD` | 任意。署名用秘密鍵のパスフレーズ。無ければ `.p8` から自動で導く |
| `SIGNPATH_API_TOKEN` / `SIGNPATH_ORGANIZATION_ID` | 任意。Windows の署名（SignPath）用。入れておくと各アプリにも配られ、windows-sign で使える。下の「Windows の署名（SignPath）」参照 |
| `BETA_CONTACT_EMAIL` / `BETA_CONTACT_FIRST` / `BETA_CONTACT_LAST` / `BETA_CONTACT_PHONE` | 任意。TestFlight 外部テスト（Beta App Review）の連絡先（メール・名・姓（ローマ字）・電話 +81…）。入れておくと各アプリにも配られ、外部テストの審査に自動で出せる |

API キーはアクセス権 **Admin**。自動署名がプロファイルを発行するのに必要。

## 初回だけ

1. runway の Settings → Actions → General → Access を「Accessible from repositories owned by the user」にする（済）
2. 上の Secrets を runway に登録する（`SYNC_TOKEN` 以外は済）
3. runway の Actions → **apple-signing** → Run workflow を `import-crosspoint` で実行する。crosspoint が持っている既存の証明書を hanger に移すので、新しい証明書は発行されない。`import-crosspoint` が失敗したら `create`（Apple 側に証明書が 2 枚増える）

`SYNC_TOKEN` は次の URL で、名前・権限が入った状態の作成画面が開く。Repository access の **All repositories** だけ選んで Generate token を押す。

https://github.com/settings/personal-access-tokens/new?name=runway-sync-secrets&description=runway+sync-secrets%3A+write+Actions+secrets+to+app+repos&expires_in=none&secrets=write

## 送信のあとに自動でやること

apple-testflight はビルドを送ったあと、続けて次のことを行う（失敗しても送信済みのビルドには影響しない）。

1. **内部テストのグループを整える**：無ければ「Internal」を作り、全ビルド自動配信をオンにし、アカウント所有者・管理者をテスターに入れる。まだ招待していない人にだけ招待メールを送る（毎回は送らない）。止めるなら `testers: false`
2. **テストの内容を書き込む**：TestFlight アプリの「テストの内容」に、最新のコミットの説明を入れる（`Co-Authored-By` などの行は除く）。自分で書くなら `whats_new: "…"`、書かないなら `whats_new: none`
3. **状態をまとめる**：実行結果のまとめ（Summary）に、最新 5 ビルドの処理・配信の状態、テスターの状態、TestFlight 画面へのリンク、次にやることを日本語で出す

各アプリに状態確認用のスクリプトやワークフローをコピーする必要はなくなった。

## TestFlight に出てこないとき（testflight-check）

runway の Actions → **testflight-check** → Run workflow（iPhone の GitHub アプリからも押せる）。

https://github.com/kajisho5/runway/actions/workflows/testflight-check.yml

- `repo` にアプリのリポ（例: `kajisho5/my-app`）だけ入れればよい。Bundle ID はそのリポの `testflight.yml` から読む
- 見るもの：配布先（repos.txt）と Secrets、ワークフローの有無、Bundle ID の登録、App Store Connect のアプリ記録、最新ビルドの処理と配信、テスターの状態
- 「直す」（`fix`）がオンなら、内部テストのグループ作成・自動配信オン・管理者のテスター追加まで行う
- 結果は実行画面の Summary に、足りないものと直し方（画面の URL つき）で出る。メールアドレスや鍵は出さない
- Linux で動くので、Mac の無料枠は使わない

## 新しいアプリを足すとき

「人」と書いた作業以外は Claude が API と Actions で行える（Claude のセッションから GitHub の API で Actions を実行できる）。人に頼むのは、Apple が API を用意していない作業だけ。

| # | 作業 | 誰が | やり方 |
|---|---|---|---|
| 1 | **アプリのリポを作る** | 人 | https://github.com/new （Claude のセッションは新しいリポを作れない）。空のままで良い |
| 2 | **Bundle ID を登録する** | Claude | runway の Actions → **apple-bundle-id** を Bundle ID・名前・platform を入れて実行（`asc.py bundle-id`）。Watch や Widget を同梱するならその分も実行する |
| 3 | **アプリ記録を作る** | 人 | https://appstoreconnect.apple.com/apps → ＋ → 新規App（Bundle ID は 2 のもの）。**Apple が API での作成を許していない**（`POST /v1/apps` は「CREATE は不可」で拒否される）ので、Web の画面でしか作れない |
| 4 | **Secrets を配る** | Claude | runway の `repos.txt` にアプリのリポを 1 行足して push（sync-secrets が自動で走る） |
| 5 | **ワークフローを置く** | Claude | アプリのリポに `templates/testflight.yml` を `.github/workflows/testflight.yml` としてコピーし、`bundle_id` / `project`（または `workspace`）/ `scheme` を書き換える |
| 6 | **TestFlight の内部グループを作る** | 自動 | 7 の送信のあとに apple-testflight が作る（上の「送信のあとに自動でやること」）。送る前に作るなら testflight-check を実行 |
| 7 | **実行する** | Claude | アプリのリポの Actions → testflight → Run workflow（API の workflow dispatch でも可）。所要 15〜35 分 |
| 8 | **実機で確認する** | 人 | iPhone の TestFlight アプリから入れる。出てこなければ testflight-check |

2〜5 が終わったかどうかは、testflight-check に `repo` を入れて実行すると一覧で分かる。

実績：kajisho5/holder-link（2026-11-12）。2・4・5・7 を Claude が行い、人がやったのは 1 と 3 だけ。

### 呼び出し側の前提

- アプリのバージョン（`CFBundleShortVersionString`）はプロジェクト側で管理する。ビルド番号は TestFlight 上の最大値 +1 を自動で付ける
- `ITSAppUsesNonExemptEncryption = NO` を Info.plist に入れておくと、TestFlight で輸出コンプライアンスの質問が出ない
- 対応プラットフォームは `ios` / `tvos` / `visionos` / `macos`。`macos` は Mac App Store 用の `.pkg` を TestFlight へ送る。署名には hanger の `mac_installer.cer`（Actions → apple-signing → `create-mac-installer` で発行）を使う。実績：kajisho5/petacal（2026-11-12）


## App Store で公開する（apple-appstore）

アプリ側に `appstore/metadata.json`（説明文・キーワード・URL・カテゴリなど）と、画面写真の artifact（`<表示種別>/*.png`、例 `APP_IPHONE_67/1.png`。iPhone Duo は `IPHONE_DUO/*.png`）を用意して呼ぶ。例：kajisho5/genba-tokei の `.github/workflows/appstore.yml`。

| 作業 | 誰が |
|---|---|
| 説明文・キーワード・URL・カテゴリ・年齢区分（該当なし）・価格（無料）・配信地域（全地域）・ビルド選択・写真・提出 | 自動（`asc.py store-prepare / store-screenshots / store-submit`） |
| **App のプライバシー**（API が無い） | 人：App Store Connect → アプリ → App のプライバシー |
| **審査用の連絡先** | 人：runway の Secrets に `BETA_CONTACT_EMAIL` / `BETA_CONTACT_FIRST` / `BETA_CONTACT_LAST`（ローマ字）/ `BETA_CONTACT_PHONE`（+81…）を登録（sync-secrets で各アプリに配られる） |
| 承認後の公開 | 人（releaseType MANUAL。App Store Connect の「このバージョンをリリース」） |

## Mac 向けプラグイン・アプリ（Developer ID 署名 + 公証）

TestFlight ではなく、Apple の公証（notarization）を通した `.dmg` / `.zip` を作る。DAW 用の VST3 / AU プラグインや、App Store 外で配る Mac アプリ向け。

1. **初回だけ**：runway の Actions → **apple-signing** を `create-developer-id` で実行する。API で Developer ID 証明書を作れなかった場合は、実行結果の Summary に手動発行の手順が出る（hanger の CSR を developer.apple.com に上げて、できた .cer を hanger に置く）
2. **リポに置く**：プラグインのリポに `templates/mac-plugin.yml` を `.github/workflows/release-mac.yml` としてコピーし、`build`（ビルドコマンド）と `products`（できたバンドルのパス）を合わせる
3. **実行する**：Actions → release-mac → Run workflow、または `v1.0.0` のようなタグを push。公証済みの `.dmg` が Artifacts に出る

- **対象リポに Secrets が無くても**、runway の Actions → **mac-release** に対象リポ（public）を入れて実行すれば同じ署名・公証ができる。runway は public なので、標準ランナーの利用は無料
- 公証は App Store Connect API のチームキーで行う（`notarytool --key`）。今の API キーをそのまま使う
- 2026/10/16 に実機ランナーで通し確認済み（ダミーの VST3 を署名 → 公証 Accepted → ステープル）
- **アプリ（.app）も対象**：同梱の拡張（.appex。Finder のクイックルック拡張など）と、`Contents/MacOS`・`Contents/Helpers` の本体以外の実行ファイル（同梱のコマンドなど）も署名し直す。これらはビルド時に埋め込まれた entitlements（拡張のサンドボックスなど）を残したまま署名する。本体の entitlements は `entitlements` 入力で渡す
- dmg に「アプリケーション」フォルダへのリンクを入れるときは `app_link: true`（ドラッグで入れる形の dmg になる）。実例は kajisho5/zippeek の `.github/workflows/release.yml`
- dmg の窓のレイアウト（背景画像・アイコンの位置・ボリュームアイコン）は `dmg_settings: <dmgbuild の設定ファイル>` で指定する。設定ファイルには `-D stage=<集めたフォルダ>` が渡る。同じフォルダの `requirements.txt` で dmgbuild を入れる。実例は kajisho5/model_600 の `packaging/macos/dmg/settings.py`。mac-release にも `readme` と `dmg_settings` の入力がある
- mac-release で `version` が空のときは、対象リポの短いコミット ID が使われる（`ref` が `v1.2.3` のようなタグなら `1.2.3`）
- AAX（Pro Tools）は PACE の署名が別途必要なので対象外
- Windows 版（VST3）の署名は別の仕組みが必要（未対応）

## Tauri アプリの自動アップデート用の署名鍵

Tauri の自動アップデートは、更新ファイルを専用の鍵で署名する。鍵は runway が作って配るので、人が鍵を見たりコピーしたりしなくてよい。

1. `tauri-updater.txt` にアプリのリポを 1 行足して保存する（**tauri-updater-key** が自動で走る）
2. 秘密鍵は対象リポの Secret `TAURI_SIGNING_PRIVATE_KEY` に入る（パスワードなし）。公開鍵は runway の `updater-keys/<owner>__<repo>.pub` に保存される
3. 公開鍵の中身をアプリに入れる（hushtv は `crates/hushtv-app/updater.pub`）

- 一度作った鍵は作り直さない（作り直すと、配布済みのアプリが更新を受け取れなくなる）
- アプリ側のビルドでは `TAURI_SIGNING_PRIVATE_KEY: ${{ secrets.TAURI_SIGNING_PRIVATE_KEY }}` と `TAURI_SIGNING_PRIVATE_KEY_PASSWORD: ""` を渡す。実例は kajisho5/hushtv の `.github/workflows/release.yml`

## Mac アプリ（Sparkle）の自動アップデート用の署名鍵

Sparkle の自動アップデートも、更新ファイルを専用の鍵（ed25519）で署名する。Tauri と同じく、鍵は runway が作って配る。

1. `sparkle-updater.txt` にアプリのリポを 1 行足して保存する（**sparkle-updater-key** が自動で走る）
2. 秘密鍵は対象リポの Secret `SPARKLE_PRIVATE_KEY` に入る。公開鍵は runway の `updater-keys/<owner>__<repo>.sparkle.pub` に保存される
3. 公開鍵の中身を、アプリの Info.plist の `SUPublicEDKey` に書く

- 一度作った鍵は作り直さない（作り直すと、配布済みのアプリが更新を受け取れなくなる）
- リリースのときは、公証済みの dmg を Sparkle の `sign_update --ed-key-file` で署名し、appcast.xml に書く。実例は kajisho5/RE-launchpad の `.github/workflows/release.yml`
- mac-notarize は、同梱したフレームワークの中の実行ファイル（Sparkle の Autoupdate など）も署名する

## うまくいかないとき

| 症状 | 原因と対処 |
|---|---|
| `Secret … が未登録` | sync-secrets が未実行か、`repos.txt` にリポが無い |
| TestFlight アプリに出てこない | runway の Actions → testflight-check を実行して、Summary の「次にやること」に従う |
| `App Store Connect に Bundle ID … のアプリが無い` | 「新しいアプリを足すとき」の 2 が未実施か、Bundle ID の不一致 |
| `GET /v1/users -> HTTP 403` の警告 | API キーが Admin ではない |
| `署名用証明書が無い` | apple-signing が未実行 |
| `署名用秘密鍵を復号できない` | `.p8` を変えた。apple-signing を `create` で実行し直す |
| archive で `maximum number of certificates` | Apple の証明書上限。apple-signing を `revoke-and-create` で実行する（crosspoint の ci/signing も使えなくなる点に注意） |
| エラー 90725 | Xcode 26 が選ばれていない。`xcode` 入力とランナーを確認 |
| `Xcode 26 が無い` | ランナーイメージが変わった。`runner: macos-26` などに変える |

## 費用

- public なアプリのリポなら、GitHub Actions の標準ランナーは無料
- private なリポは無料枠を消費し、macOS は Linux の 10 倍で減る（Free プランの 2,000 分なら、macOS で実質 200 分、ビルド 10 回前後）
- runway 側の apple-signing / sync-secrets は Linux ランナーで数十秒なので、ほぼ消費しない

## 確認済み / 未確認

- **確認済み**：ワークフロー構文（actionlint + shellcheck）。testers / whats-new / status / check-ids を模擬 API サーバーで確認（2026-11-12）。`asc.py` の各コマンドを模擬 API サーバーで確認（アプリ検索、ビルド番号、証明書の作成と失効、分割アップロードと MD5、処理待ち）。crosspoint 方式で暗号化された秘密鍵の復号（改行や CRLF の違いを含む 12 通り）
- **未確認**：本物の Mac ランナーでの通し実行。tvOS / visionOS / Watch 同梱の実アプリでの動作。中核の処理（自動署名、Build Uploads）は crosspoint で TestFlight 到達済み

## 更新ルール

各アプリは `@main` で呼ぶ（1 人開発なのでタグ管理を省く）。runway の main を直せば全アプリに即反映される。push 時に selfcheck が走る。
互換性が壊れる変更をするときだけ、事前にタグ（例: `v2`）を切って各アプリをそのタグに固定する。古い `v1` タグは旧方式（fastlane match）時代のもので、使っていない。

`scripts/asc.py` を編集したら `python3 scripts/embed.py` を実行してからコミットする。忘れると selfcheck が落ちる。

## Windows の署名（SignPath）

Windows の exe / msi に署名して「発行元不明」の警告を出にくくする。無料の SignPath Foundation（OSS 専用）を使う。
くわしい決まりと手順は `docs/playbook.md` の「8. Mac アプリ・Windows アプリ」。

- アプリ側に `templates/windows-sign.yml` を置く。ビルドはアプリ自身のリポで動かす（SignPath がリポ・ブランチ・コミットを照合するため）
- 実行すると、まとめ（Summary）に SignPath の承認ページのリンクが出る。そこで「Approve」を押すと、署名済みファイルが artifact と GitHub のリリースに載る
- 署名の発行元は「SignPath Foundation」になる
