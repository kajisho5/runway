# Apple アプリを Mac なしで作って出す手順（Claude 向けの引き継ぎ書）

> **Claude へ**：新しいセッションで Apple のアプリ（iPhone・iPad・Apple Watch・Mac）を作る・出すときは、まずこのファイルを全部読むこと。
> ここに書いたことは、TwinKeys（`kajisho5/ableton-twinkeys`）で実際にやって、うまくいった方法です（2026年11月）。
> 2026年12月に onsec（`kajisho5/onsec`）で分かったことを 3-0 と `docs/notes/` に足しました。
> 実物のコードは TwinKeys のリポジトリにあります。読むときは `add_repo` で `kajisho5/ableton-twinkeys` を読み取り用に足してください。
> 持ち主は **iPhone しか持っていません（Mac・Windows なし）**。手順は iPhone の Safari と GitHub アプリでできる形で書くこと。

## 0. 大事な決まり

- **個人の情報（名前・メールアドレス・電話番号）はファイルに書かない。** runway の Secrets に入っている（`BETA_CONTACT_EMAIL` など、`secrets.env.example` を参照）。足りないものは持ち主に聞く。作って入れない。
- 鍵（App Store Connect API キー、証明書）も Secrets にある。ファイル・ログ・コミットに出さない。
- **審査に出すボタン（Add for Review → Submit for Review）は持ち主が押す。** 自動で出そうとすると Claude の安全チェックで止められた（2回）。準備は全部自動でやって、最後のボタンだけ手順を渡す。
- 見本のデータに実在の名前を使わない（明らかに架空のものにする）。
- 画面があるものは、設計書と絵（SVG→PNG）を見せて、承認（「GO」か「おまかせ」）をもらってから作る。
- **iPad は横向きを基本に設計する。縦向きも必ず作る。**
  - 設計書と絵は横向き（13 インチなら 1376×1032pt）を主にして描き、縦向き（1032×1376pt）の絵も添える。
  - 実装は両方の向きで崩れないようにし、CI の画面写真で両方を確かめる。
  - 持ち主に見せる画像と App Store の画面写真は横向きにする（下の 5）。縦向きだけで出すと、やり直しになる。
- **持ち主に頼む前に、runway の Actions でできないか確かめる。** 頼むのは、Apple が API を用意していない作業だけ。

## 1. 全体の流れ

| 順番 | やること | 誰が | どこで |
|---|---|---|---|
| 1 | Bundle ID を登録する（Claude）→ App Store Connect のアプリを作る（持ち主） | 両方 | 下の 3-1 |
| 2 | アプリのリポジトリを runway の配布先に足す | Claude | runway の `repos.txt` → Actions「sync-secrets」 |
| 3 | TestFlight に送るワークフローを置く | Claude | `templates/testflight.yml` をコピー |
| 4 | TestFlight で試す | 持ち主 | iPhone の TestFlight アプリ |
| 5 | App Store の中身を自動で入れる | Claude | `templates/appstore/`（下の 4） |
| 6 | 画面写真 | Claude | CI のシミュレーターで撮る（下の 5） |
| 7 | 検索結果の画像（iOS 27 以降の検索では、これが画面写真の代わりに出る。必ず作る）・ヘッダー動画（任意） | Claude | Python で SVG → rsvg-convert → ffmpeg（下の 6） |
| 8 | 手でしかできない項目（プライバシーの答えなど） | 持ち主 | 下の 4-3 |
| 9 | 審査に出す | 持ち主 | 下の 7 |

## 2. もう済んでいること（アカウント全体で1回だけ）

- App Store Connect API キー、Team ID、共有の署名用証明書（`kajisho5/hanger`）→ runway の Secrets。
- 有料アプリの契約・税・口座 → 有効（2026年10月〜）。
- EU の「トレーダー」の申告（DSA）→ 有効。TwinKeys Remote は **EU の27か国では配っていない**（トレーダーとして住所などを出さないため）。新しい有料アプリも同じにするかは持ち主に聞く。

## 3. 新しいアプリの始め方

### 3-0. 最初に決めること（毎回聞いていたことのまとめ）

作り始める前に、この表を持ち主に見せて、**変える所だけ**を1回で聞く。1つずつ聞かない。
「前回の答え」は onsec（2026年12月）と TwinKeys Remote（2026年11月）のもの。新しいアプリで自動的に同じにはしない。

| 決めること | 前回の答え | メモ |
|---|---|---|
| 作り方 | Swift＋SwiftUI で最初から作る | **Web の画面をアプリで包む作りにしない。** 審査の決まり 4.2（[最低限の機能](https://developer.apple.com/app-store/review/guidelines/#minimum-functionality)）で落とされるおそれがあり、onsec は公開の直前に全部作り直した |
| 対応する端末 | iPhone と iPad。iPhone Duo（折りたたみ）も | Duo は `docs/notes/iphone-duo.md` |
| 画面の向き | iPad は聞かずに、横向きを基本にして縦向きも作る（上の 0）。iPhone はアプリごとに聞く | onsec は横が既定で、ボタンで縦にできる |
| 画面の言葉 | 日本語と英語。端末の言語で自動で切り替える | ストアの説明文・画像・紹介ページも両方作る |
| 値段 | アプリごとに聞く | onsec は買い切り100円、TwinKeys Remote も有料。広告とアプリ内課金はなし |
| 配る国 | EU の27か国を外す | 理由は 2 のとおり。onsec は中国も外した |
| データ | 集めない | サーバーを使うなら、通信の記録（IP アドレスなど）も残さない設定にする。そうすればプライバシーの答えを「集めない」にできる |
| 年齢の区分 | 全部「なし」 | 当てはまる中身があるアプリだけ聞く |
| 著作権の表示 | © SEVENTHWELL | |
| 問い合わせ先 | 持ち主に聞く | サポートのページとプライバシーポリシーに公開される。0 の決まりのとおり、ここには書かない |
| 公開のしかた | 手動でリリース | 審査を通っても、持ち主が押すまで並ばない |
| 紹介ページ・プライバシーポリシー・サポートのページ | 3つとも作る（日・英）。聞かずに、**Astro** で作って **`アプリ名.seventh-well.com`** に置く（iPhoneアプリだけ） | App Store に URL が必須。分け方と公開のしかたは下の 3-3、作り方は `docs/notes/site.md` |
| ストアの画像 | 検索結果の画像と、見出し入りの5枚（日・英） | `docs/notes/store-slides.md` |
| ウィジェット・フロート表示 | 要るかを聞く | `docs/notes/widget-clock.md`、`docs/notes/float-pip.md` |

### 3-0-1. 作り方の資料（要るときだけ読む）

| 資料 | 中身 |
|---|---|
| `docs/notes/widget-clock.md` | ウィジェットに秒まで動く時計を出す |
| `docs/notes/float-pip.md` | ほかのアプリの上に小窓で出す（ピクチャ・イン・ピクチャ） |
| `docs/notes/iphone-duo.md` | iPhone Duo の折り目をよける並べ方、CI での撮り方、App Store への画像の送り方 |
| `docs/notes/site.md` | 紹介・サポート・プライバシーポリシーのサイト：何で作るか（Astro）、日本語と英語の分け方、入れる物、公開前の点検 |
| `docs/notes/store-slides.md` | App Store の画像：作る順番、必要な大きさ、見せ方の決まり、作り方、公開したあとの出し分け |
| `docs/notes/upload-errors.md` | Apple から「ビルドに問題があります」のメールが来たとき |

新しいことが分かったら、ここに資料を足して表に1行書く。playbook 本体は長くしない。

### 3-1. Bundle ID とアプリの登録
1. （Claude）runway の Actions「apple-bundle-id」を、Bundle ID（例 `io.github.kajisho5.<名前>`）・名前・platform を入れて実行する。Apple Watch アプリを付けるなら `<Bundle ID>.watchkitapp` も同じように実行する。持ち主には頼まない。
2. （持ち主が iPhone の Safari で。Apple が API での作成を許していないため）<https://appstoreconnect.apple.com/apps> →「＋」→「新規 App」→ プラットフォーム・名前・主な言語・Bundle ID・SKU →「作成」。
3. （持ち主）出てきた Apple ID（数字）を Claude に教える。

### 3-2. runway につなぐ（Claude）
- runway の `repos.txt` にアプリのリポジトリを1行足して push → Actions「sync-secrets」を動かす（Secrets がアプリのリポジトリにコピーされる）。
- `templates/testflight.yml` をアプリのリポジトリの `.github/workflows/testflight.yml` にコピーして、`bundle_id`・`project`・`scheme`（Watch があれば `extra_sdks: watchOS`）を書き換える。
- TwinKeys では、プロジェクトは XcodeGen（`iOS/project.yml`）で作り、ビルド番号は runway が自動で上げる。
- iPhone しかないので、**作業ブランチの特定のファイルを変えて push すると動く**ようにすると便利（TwinKeys：`iOS/testflight-request.txt` に1行足すと TestFlight に送る）。

### 3-3. 紹介ページ・プライバシーポリシー・サポートのページ（Claude）

**この節は、iPhoneアプリだけの決まりです。** MacやWindowsのアプリのページには当てはめません（例：matchback は GitHub Pages に置く）。

- **アプリごとに `アプリ名.seventh-well.com` を作って、3つともそこに置く。**（例：`sotto.seventh-well.com`、`onsec.seventh-well.com`）
  `seventh-well.com/アプリ名/` のように公式サイトの下へ置いたり、GitHub Pages や `workers.dev` のアドレスを App Store に登録したりしない。

| ページ | App Store Connect の欄 | 日本語 | 英語 |
|---|---|---|---|
| 紹介（`/` をアプリ本体が使うときは `/about/`） | マーケティング URL | `/` | `/en/` |
| サポート（問い合わせ先・よくある質問） | サポート URL | `/support/` | `/en/support/` |
| プライバシーポリシー | プライバシーポリシー URL | `/privacy/` | `/en/privacy/` |

- **サイトは Astro で作る。** 日本語と英語の分け方、入れる物（リンクを貼ったときの画像、App Store の案内など）、公開前の点検は `docs/notes/site.md` にある。作る前に読む。
- ページのファイルは、アプリのリポの `site/` に置く。公開は `kajisho5/tower` を使う：`projects/アプリ名.toml` に登録し（DNS の目印と、公開用の鍵）、アプリのリポから tower の `deploy-workers.yml` を呼ぶ。実物は tower の `projects/notecue.toml` と、NoteCue の `.github/workflows/deploy-site.yml`。
- `listing.json` の `marketingUrl`・`supportUrl`・`privacyPolicyUrl` も、このアドレスにする（ひな形には TwinKeys のアドレスが入っているので書き換える）。
- **アドレスを変えるときは、前のアドレスを消さずに、同じ中身の新しいページへ転送する。** App Store の登録と、配り終えたアプリの中のリンクは、前のアドレスのままだから。NoteCue と Sotto で実際にやっている。
- 例外：TwinKeys は、この決まりより前に GitHub Pages で公開したので、そのままにしてある。

## 4. App Store の中身を自動で入れる

`templates/appstore/` に TwinKeys で使った実物を置いてある：

| ファイル | 中身 |
|---|---|
| `asc_appstore.py` | App Store Connect API で「審査に出す直前」まで入れる（バージョン、名前・説明・キーワード（日・英）、カテゴリ、年齢制限、著作権、価格、配る国（EU を外す）、審査メモ、画面写真、ビルド）。何回動かしても大丈夫 |
| `asc_beta.py` | TestFlight の外部テスト（公開リンク、テスト内容、ベータ審査） |
| `appstore-prepare.yml` | 上を GitHub Actions で動かすワークフロー |
| `listing.example.json` | 入れる中身（TwinKeys の実物。文面を新しいアプリのものに書き換える） |

**新しいアプリに使うとき**：`asc_appstore.py` の中の「TwinKeys Remote」と書いてある所（アプリ名、無料・有料の文面チェック、最後の表示）を書き換える。`grep -n "TwinKeys" asc_appstore.py` で全部見つかる。

### 4-1. 分かったこと（つまずいた所）
- 価格：`manualPrices` が 404（"no resource of type 'null'"）を返すのは「まだ価格がない」という意味。エラーではない。
- 配る国：最初は `appAvailabilityV2` を作る。もうあるときは `PATCH /v1/territoryAvailabilities/{id}`（`available: false`）で EU の国だけ止める。
- 「このバージョンの新機能」は、最初のバージョンでは送れない（2つ目から）。
- Apple Watch の画面写真は、決まった大きさ（例 416×496）で、透明（アルファ）を取りのぞいてから送る。
- 主な言語は English (U.S.)、日本語も入れる。
- **年齢区分の質問は増えることがある。** 2026-11-16 に、位置情報の共有（`sharedLocation`）と、出会い・交際（`datingAndRelationships`）が増えた。新しく出すときも更新のときも回答が要り、公開中のアプリも全部、2027-01-12 までに答える必要がある（[Apple の告知](https://developer.apple.com/news/?id=yxkh08us)）。公開中のアプリが更新を出さずに答えられるかは、告知に書かれていない。Apple の一覧では、年齢区分に「いつでも変えられる」の印が付いていない（[変えられる項目の一覧](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties/)）。`asc.py` も、準備中のバージョンがないと年齢区分を書き込めない。2026-11-16 より後に更新を出していないアプリは、まず App Store Connect の「App 情報」で答えられるか見て、できなければ期限までに更新を出す。増えた2項目は `asc.py` とひな形に入れてある。アプリのリポにコピー済みの `listing.json` は自動では変わらないので、そちらにも2行足す。

### 4-2. 審査メモ
4000 バイト以内。Mac など相手の機械がないと動かないアプリは、**アプリの中に「サンプルで試す」ボタンを付ける**（架空のデータで全部の画面を見られる）と審査が通りやすい。TwinKeys Remote はこれで通った。

### 4-3. API でできないので持ち主が手でやる
1. App のプライバシー：「Get Started」→「No, we do not collect data from this app」→「Save」→「Publish」。
2. 有料アプリの契約などが切れていないか：<https://appstoreconnect.apple.com/business>
3. EU の申告の質問が出たら「This is not a trader account」（EU で配らない場合）。
4. （2026年12月に変わった）ヘッダー・検索結果の画像は API で送れる。下の 6。

## 5. 画面写真

- CI（macOS ランナー）のシミュレーターで撮る。アプリに起動引数（TwinKeys：`-demo`、`-target qlab` など）で見本のデータを出す仕組みを作っておく。
- 横向きで撮った画像は、向きを直してから使う（ffmpeg `transpose=2`）。
- **iPad は横向きで撮る**（13 インチ：2752×2064）。縦向き（2064×2752）は、崩れていないかの確認用に撮り、App Store には出さない。大きさの一覧：https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications/
- App Store に必要な大きさ：iPhone は 6.9 インチ（1320×2868）を作れば、必須の 6.3 インチは縮小した画像で補われる。iPad に対応するなら 13 インチ、Watch アプリがあるなら Apple Watch も必須。**iPhone Duo は 2027年4月から必須**（iOS 27.1 以降の SDK で作るアプリ）。大きさと送り方は `docs/notes/iphone-duo.md`。
- 何枚目に何を見せるか、してはいけないことは `docs/notes/store-slides.md`。

## 6. ヘッダー動画・検索結果の画像（iOS 27 以降の App Store に出る）

- **検索結果の画像は必ず作る。** iOS 27 以降の検索では、登録してあると画面写真の代わりにこれが出る（[Apple の説明](https://developer.apple.com/app-store/asset-best-practices/#search-results)）。ヘッダーは任意。
- 大きさ：ヘッダー 21:9（3840×1646）の画像か動画（5〜30 秒、音なしでくり返す）、検索結果 3:2（3840×2560）。値段・URL・©・ほかのストアのロゴは入れない。日本語・英語の両方。
- 作り方：Python（標準ライブラリだけ）で SVG を書く → `rsvg-convert` で PNG → `ffmpeg` で H.264・30 fps・無音の AAC 付きの mp4。
- 持ち主に気に入られた作り：「キーノート風」（黒い背景、短い大きな見出し、アプリの画面を大きく、1場面ずつ）。分かりにくいもの・地味なものは却下された。実物：TwinKeys の `design/appstore-creative/keynote.py`、設計 `docs/design-appstore-creative.md`。
- **アプリの今の見た目で描くこと**（古い見た目で作ってやり直しになった）。
- **大事なものを置ける範囲はせまい**（外は機種や向きで切れる）。ヘッダーは 1646×661（左上 x 1097, y 493）、検索結果は 2168×1030（x 836, y 765）。見出し・アプリの画面の見せたい所はこの中、外は切れてもよい飾りだけ。画像は透明なし。ヘッダーは PNG だけ。出典：<https://developer.apple.com/help/app-store-connect/reference/app-information/creative-assets-specifications>
- 画像は HTML を Playwright（Chromium）で撮る作り方でもよい（Sotto：`design/store/assets.js`。`--guide` で範囲の線を重ねて確かめる）。
- **入れ方（Claude、API）**：`templates/appstore/asc_creative.py`（2026年12月、Sotto で日本語・英語の 4 枚を入れた）。アセットライブラリに上げて（`appAssetLibraryImages`、category は `CREATIVE_ASSETS`）、バージョンの各言語に置く（`appAssetLibraryPlacements`、placementType は `PRODUCT_PAGE_HEADER_ASSET`／`APP_STORE_SEARCH_RESULTS_ASSET`）。出典：<https://developer.apple.com/documentation/appstoreconnectapi/app-asset-library>
  - 枠の名前（placementGroup）は決め打ちにせず `appAssetLibraryRefData` から読む（Sotto では `DEFAULT_PROFILE` だった）。
  - 画像の名前（referenceName）は重ねられない（409 DUPLICATE）。入れ替えは「置き場所を外す → 前の画像を消す → 上げる → 置く」の順。
  - 確定は `uploaded: true` だけ（画面写真とちがい checksum は送らない）。処理が終わる（`PREPARE_FOR_SUBMISSION`）まで待ってから置く。
  - 途中で 1 回だけ 401 が出た。鍵の `iat` を 30 秒前にして、上げかけ（`AWAITING_UPLOAD`）を次の実行で片づけるようにした。
  - まだ確かめていない：動画（`appAssetLibraryVideos`）、ストアでの実際の切り抜かれ方。
- 入れ方（持ち主が手でやる場合）：App Store Connect のバージョンのページ →「Header and Search Results」→ ヘッダーと検索結果にそれぞれ選ぶ → 言語を日本語に変えて、日本語版も入れる。
- 持ち主が「ヘッダー」「検索用の画像」「バナー」と言ったら、この欄のこと（サイトの画像や画面写真ではない）。

## 7. 審査に出す（持ち主）

1. `https://appstoreconnect.apple.com/apps/<Apple ID>` → 左の「iOS アプリ」の下の「〇〇 提出準備中」。
2. ビルドの欄が正しい番号か確かめる。
3. 右上の「審査用に追加」→「審査へ提出」。
4. 結果はふつう1日くらい。通ったら自動で公開（「手動でリリース」にしているときは「このバージョンをリリース」を押す）。

## 8. Mac アプリ・Windows アプリ

- Mac（App Store 外で配る）：runway の `mac-notarize.yml` で Developer ID の署名と公証。TwinKeys は `VERSION` ファイルを変えて main に入れると、ビルド・公証・GitHub のリリースまで自動（`release.yml`）。
- Windows：TwinKeys は CI で Microsoft Store 用の MSIX を作る（`windows.yml`、`docs/windows-store-submit.md`）。Microsoft の開発者登録は個人なら無料。
- Windows（Store 外で配る exe / msi）：runway の `windows-sign.yml` で SignPath に署名を頼む。雛形は `templates/windows-sign.yml`。
- Windows（動作の確認）：`.bat` や exe は、渡す前に runway の `windows-check.yml` で実際に動かす。記録と画面写真が artifact に残る。雛形は `templates/windows-check.yml`。公開リポなら、雛形を置かなくても runway の Actions「windows-check」に `repo` と `command` を入れて動かせる。
  - **確かめられないこと**：PowerPoint など Office が要るもの、Windows 11 だけの設定（ランナーは Windows Server）、管理者の確認画面（ランナーは最初から管理者）、つないだ機器。持ち主に渡すときに「未確認」と書く。

### 8-1. SignPath で署名するときの決まり（2026年12月に公式ページで確認）

条件の原文：https://signpath.org/terms　GitHub 連携：https://docs.signpath.io/trusted-build-systems/github

- **対象は OSS だけ。** 全部が OSI 認定のライセンス（MIT など）で、有料版を別に売る二重ライセンスは不可。非公開の部品も入れない。有料アプリ・非公開リポには使えない。
- **アプリごとに申請。** SignPath Foundation が1件ずつ判断する。すでにリリースしていて、機能がダウンロードページ（README など）に書いてあることが前提。
- **署名の発行元は「SignPath Foundation」と出る**（SEVENTHWELL ではない）。
- **リリースのたびに人が承認する。** 自動では通せない決まり。windows-sign はまとめ（Summary）と通知に承認ページのリンクを出して、最大 `approval-minutes` 分（既定 300、上限 330）待つ。持ち主は iPhone の Safari でそのページを開いて「Approve」を押す。間に合わなかったら、もう一度実行する（新しい承認ページが出る。古い依頼は SignPath の画面で取り消してよい）。
- **ビルドはアプリのリポで、GitHub のランナーで。** SignPath はリポの URL・ブランチ・コミット・ビルドの URL を照合する。mac-release のように runway 側から他のリポをビルドする形では通らない。
- **リポに「Code signing policy」を載せる。** README とリリースのページから見えるようにする。雛形は `templates/windows/CODE_SIGNING_POLICY.md`（SignPath の名前、チーム（承認する人）、個人情報の扱い）。
- **GitHub と SignPath の両方で2段階認証。**
- **製品名とバージョン：** 署名する exe の製品名はプロジェクト名と同じにし、1回のビルドの中で製品のバージョンをそろえる。

### 8-2. 新しいアプリでの手順

1. （持ち主）https://signpath.org/apply から申請する。Claude が申請文と Code signing policy を下書きする。
2. （持ち主、審査が通ったら）SignPath の画面で、プロジェクトを作る：
   - リポの URL を入れる
   - 「Trusted Build Systems」で GitHub.com をつなぐ
   - Artifact Configuration に `templates/windows/signpath-artifact-configuration.xml` を貼る（ファイルの置き場所が違えば Claude が直す）
   - 署名ポリシー（slug は `release-signing` にすると雛形のまま使える）
3. （初回だけ）runway の Secrets に `SIGNPATH_API_TOKEN`（CI 用ユーザーの API トークン。そのユーザーを各プロジェクトの Submitter にする）と `SIGNPATH_ORGANIZATION_ID` を入れ、sync-secrets を実行する。
4. （Claude）アプリのリポを repos.txt に足し、`templates/windows-sign.yml` を置いて、ビルドの部分をそのアプリに合わせる。`CODE_SIGNING_POLICY.md` を置いて README からリンクする。
5. GitHub でリリースを公開すると、ビルド → 承認待ち → 署名 → 署名の確認 → リリースに載る、まで進む。

### 8-3. まだ確かめていないこと（最初のアプリで確かめて、ここを書き直す）

- 共通ワークフロー（runway）を呼ぶ形で SignPath の照合が通るか（ビルドも署名の依頼もアプリのリポの中で動くので通る見込み）
- 署名の確認（osslsigncode）が、SignPath Foundation の署名を正しく「OK」と判定するか
- Tauri の NSIS インストーラーは、中に入る本体の exe までは署名されない（インストーラー自体と、外に出した本体の exe は署名される）

## 9. 持ち主とのやりとり

- 日本語で、短く、専門用語には一言説明を付ける。英語で返さない。
- 事実・推測・不明を分け、変わりうる情報は公式のページで確かめて URL を書く。
- サイトで操作が必要なときは、その画面の URL と、どこを押すかを書く。
