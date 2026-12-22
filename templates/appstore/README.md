# App Store の自動登録（TwinKeys Remote で使った実物）

`kajisho5/ableton-twinkeys` から 2026-11-15 に写したもの。使い方と注意は `docs/playbook.md` の 4 章。

- `asc_appstore.py`：アプリの `scripts/` に置く。「TwinKeys Remote」と書いてある所を書き換える（`grep -n TwinKeys asc_appstore.py`）。iPhone Duo の画像を送る処理は、2026-12-23 に runway で足した（TwinKeys の実物にはまだ無い）。
- `asc_beta.py`：TestFlight の外部テスト。
- `appstore-prepare.yml`：アプリの `.github/workflows/` に置く。ブランチ名・既定のバージョン・ビルド番号・価格を書き換える。
- `listing.example.json`：アプリの `docs/appstore/listing.json` として置き、文面を全部書き換える。
- `asc_creative.py`：ヘッダーと検索結果の画像（playbook の 6 章）。Sotto の実物を 1 つのファイルにまとめたもの。まとめた形ではまだ動かしていない。
