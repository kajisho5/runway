# iPhone Duo（折りたたみ）に対応する

onsec でやった方法です（2026年12月）。実物は onsec の `ios/App/Clock/ClockScreen.swift`（`Fold`）、`scripts/ios_duo_shots.sh`、`.github/workflows/ios-duo.yml`。

出典：https://developer.apple.com/documentation/technologyoverviews/preparing-your-app-for-iphone-duo 、https://developer.apple.com/documentation/swiftui/reservedregion

## 決まり（事実）

- 半分だけ開いているとき、折り目は「よけるべき場所」として届く。全開のときは届かない。自分で描く画面は、自分でよける。
- SwiftUI では `GeometryProxy.reservedRegions(kind: .division)` で折り目の場所が分かる（iOS 27.1 以上）。
- 折り目が縦に走る（本のように開く）なら左右に、横に走る（机に立てる）なら上下に、画面を2つに分ける。
- 並べ方は、端末の種類や向きではなく、画面の大きさと折り目の場所で決める（Apple の説明）。

## やり方

- 折り目があるときだけ、画面を2つに分けて、折り目の幅を空ける。ないときは今までどおり1つ。
- 外側の画面はカメラの穴が片側にある。左右の余白を同じ幅にして、中身を真ん中に置く。
- 開いた内側の画面では、アプリで向きを固定しない。固定すると、持ち方を変えたときに画面が回らない。
- 分けた片方が狭すぎるとき（onsec は 120〜160 ポイント未満）は分けない。

## CI のシミュレーターで撮る

- 端末の名前は「iPhone Duo」。画面は2つあり、`simctl io <端末> screenshot --display=1` が外側、`--display=3` が内側。
- 起動したときは閉じている。`simctl` に開く命令はない。
- 開くには `devicehubctl`（MIT、`ChrisThoma/devicehubctl`）の `hinge <角度>` を使った。中身を読んで確かめたコミット（`698df0560293cdb16023b2e3d8a0039d6d347e31`）に固定する。Apple が公開していない窓口を使うので、Xcode が変わると動かなくなりうる。CI だけで使い、アプリには入れない。
- `hinge 180` で全開、`hinge 100` で半開きになった。
- 1枚撮るのに約3.3分かかる。6枚で、道具の準備を入れて40分ほど。ワークフローの制限時間は長めにする（onsec は 90分）。

## App Store に画像を出す

大きさの出典：https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications

| 画面 | 縦向き | 横向き |
|---|---|---|
| 外側（閉じたとき） | 1398×2034 | 2034×1398 |
| 内側（開いたとき） | 2007×2853 | 2853×2007 |

- 上の撮り方で CI が撮る画像は、この大きさのまま使える。
- 外側と内側は同じ枠に入る。**合わせて10枚まで**で、ファイル名の順に並ぶ（`01-inner.png`、`02-outer.png` のように番号を付ける）。
- PNG で入れる。シミュレーターで撮った画像には透明（アルファ）が付いていて Apple は受け付けないが、送るときに自動で取りのぞく。
- 内側は幅も高さも奇数。ffmpeg で画像を作るときに 2006×2852 に丸められたことがある（`format=rgb24` を付けたら直った）。

### 送り方

- **共通ワークフロー `apple-appstore.yml`（`asc.py store-screenshots`）**：画面写真の artifact に `IPHONE_DUO` フォルダを作り、外側と内側の PNG を一緒に入れる。
- **ひな形の `asc_appstore.py`**：`listing.json` の `screenshots.sets` に、`"displayType": "IPHONE_DUO"` の組を足す。見本は `templates/appstore/listing.example.json`。
- **2026-12-23 より前にひな形を写したアプリ（onsec、TwinKeys）**には、この処理がない。[この処理を足した PR](https://github.com/kajisho5/runway/pull/25) の `templates/appstore/asc_appstore.py` の差分を `patch` で当てる。TwinKeys はそのまま当たる。onsec は最後の1か所（`step_screenshots` の呼び出し）だけ、言語ごとの画像に合わせて手で直す（どちらも 2026-12-23 に試しただけで、アプリのリポにはまだ入れていない）。

### しくみ

- 新しいアセットライブラリの API を使う（[Apple の説明](https://developer.apple.com/documentation/appstoreconnectapi/placing-assets-on-your-app-store-surfaces)）。画像をライブラリに上げ、処理が終わるのを待って、各言語の枠に置く。検索結果の画像（playbook の 6）と同じ仕組み。
- 枠の名前と受け付ける大きさは、毎回 Apple の一覧から読む。今の枠は `IPHONE_DUO_PROFILE` の1つ。
- 同じ画像は上げ直さず、もう同じ並びなら何も書き換えない。途中で止まっても、もう一度動かせば続きから入る。
- 入れ替えで外した画像は、ライブラリに残る（公開中のバージョンが使っているかもしれないので消さない）。
- **古い API でも、`APP_IPHONE_DUO` という名前なら入る**（2026-12-23 に確認）。ただし Apple の公開している[表示種別の一覧](https://developer.apple.com/documentation/appstoreconnectapi/screenshotdisplaytype)にない名前で、その API 自体が非推奨なので使わない。

### 確かめたこと・まだのこと

- 確かめた（2026-12-23）：App Store に出さない DIALBOX の下書きで、`asc.py` と `asc_appstore.py` の両方から外側と内側の画像（透明つきも）を入れ、並べ替え、読み直して、消した。3枚で28秒。
- まだ：この方法で入れた画像で審査に出すこと。公開ページでの見え方と、iPhone Duo 対応のバッジ。

## できなかったこと

- **机に立てる向き（上下に開く持ち方）は、CI では撮れなかった。** `devicehubctl rotate` は、窓を開けていないと「DeviceHub isn't running」、開けても「No "Rotate Left" control」で断られた。アプリの側から向きを変える命令も、内側の画面では効かなかった。
- このため、上下の並びは画面で確かめられていない。左右の並びと同じ仕組みで組んである。実機で確かめたら、ここを書き直す。
