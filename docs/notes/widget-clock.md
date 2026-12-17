# ウィジェットに秒まで動く時計を出す

onsec（`kajisho5/onsec`）でやった方法です（2026年12月）。実物は onsec の `ios/Widgets/OnSecWidgets.swift`、`ios/OnSecCore/Sources/OnSecCore/WidgetClock.swift`、設計は `docs/widget/design.md`。

## Apple の決まり（事実）

| 決まり | 出典 |
|---|---|
| ウィジェットは常に動いているわけではない。1秒ごとに動かせる文字は `Text(date, style: .timer)` などの決まった仕組みだけ | https://developer.apple.com/documentation/widgetkit/displaying-dynamic-dates |
| 更新できる回数は、よく見られるウィジェットで1日およそ40〜70回 | https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date |
| 予定表（タイムライン）の項目は5分以上あけるのが目安 | 同上 |

このため、アプリ本体のような自由な描画（ミリ秒、秒の輪、背景の動き）はウィジェットではできない。先に持ち主にそう伝える。

## やり方

- 時刻は「今日の0時」から数えるタイマーの文字で出す。これで 時:分:秒 が1秒ごとに進む。
- 予定表は1時間ごとに区切る。24時間表示の0時台は、タイマーが「分:秒」だけになるので、前に「0:」や「0:0」の文字を付けてそろえる。
- ウィジェット自身が時刻サーバーに問い合わせて合わせる。アプリとデータを共有しない（共有の保存場所 App Group を使わなければ、Apple 側の追加の登録が要らない）。
- 合わせてから長くたったら「未同期」と出す項目を、予定表に先に入れておく。
- XcodeGen では、ウィジェットを `type: app-extension` の部品として足し、アプリ本体の `dependencies` に入れる。Bundle ID は `<アプリの Bundle ID>.widgets`。

## 署名

- ウィジェット用の Bundle ID を、持ち主が手で登録する必要はなかった。runway の自動の署名（`apple-testflight.yml`）のままで、署名と TestFlight への送信が通った（onsec バージョン 1.2、2026-12-17）。App Group などの追加の機能を使わない場合の話。

## つまずいた所

- Swift 6 では、`TimelineProvider` の完了の関数を別の処理に渡すとビルドが通らない。`@unchecked Sendable` の入れ物に包んで渡した。
- Swift Testing で `#expect(list.allSatisfy(\.stale))` はビルドが通らない。先に `let` で受けてから `#expect` に渡す。
- 予定表の計算（区切る時刻、0時台、夏時間、30分ずれる地域）は、画面なしでテストできる形に分けておく。

## まだ確かめていないこと

- ウィジェットは自動で画面に置けないので、CI のシミュレーターでは見た目を確かめられない。持ち主に TestFlight で見てもらう。
- タイマーの文字で好きな書体が使えるか。
