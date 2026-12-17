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

## できなかったこと

- **机に立てる向き（上下に開く持ち方）は、CI では撮れなかった。** `devicehubctl rotate` は、窓を開けていないと「DeviceHub isn't running」、開けても「No "Rotate Left" control」で断られた。アプリの側から向きを変える命令も、内側の画面では効かなかった。
- このため、上下の並びは画面で確かめられていない。左右の並びと同じ仕組みで組んである。実機で確かめたら、ここを書き直す。
