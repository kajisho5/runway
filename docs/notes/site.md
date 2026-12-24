# アプリのサイトの作り方（紹介・サポート・プライバシーポリシー）

置き場所とアドレスの分け方、公開のしかたは `docs/playbook.md` の 3-3（iPhoneアプリだけの決まり。MacやWindowsのアプリは、置き場所と公開のしかたを当てはめない）。ここには、何で作るかと、中に入れる物をまとめる。

2026年12月に見比べたら、決まりがなかったので、アプリごとに Astro・Next.js・Vite・Python の4通りに分かれていた。**新しく作るサイトは、下にそろえる。持ち主には聞かない。**

## 1. 何で作るか

| | 決まり |
|---|---|
| 作り方 | **[Astro](https://docs.astro.build/en/getting-started/)＋TypeScript**。作るときの最新の安定バージョンを使う |
| 動く部分 | ページの中の `<script>` に TypeScript で書く。複雑な画面だけ、その部分だけを React にする |
| 書体 | サイトの中に置く（外のサーバーから読まない）。日本語は、使う文字だけに絞る。配ってよい許諾の書体を使い、許諾の文も一緒に置く |
| 公開 | HTML などのファイルを置くだけにする（Cloudflare Workers の `assets`）。鍵とドメインは `kajisho5/tower` |

Astro にするのは、できあがりが HTML だけになって軽いから。同じ小さな変換ページを作って比べたら、圧縮後で Astro が 0.7KB、Svelte が 15.6KB、React が 57.3KB だった（2026年12月に測った）。

## 2. 日本語と英語

- 日本語は `/`、英語は `/en/` の下に置く。3つのページとも、両方の言葉で作る。
- **`<html lang>` はページごとに変える**（日本語は `ja`、英語は `en`）。間違えると、読み上げのソフトが英語を日本語の発音で読んでしまう。誠実QRリーダーでは、英語のページも `ja` のまま公開していた。
- 日本語と英語のページに、お互いのアドレスを `hreflang` で書く（`ja`、`en`、`x-default` は英語）。画面にも、切り替えのリンクを置く。
- 英語のページには、英語で撮ったアプリの画面を使う。

## 3. 入れる物

| 物 | 決まり |
|---|---|
| リンクを貼ったときの画像 | 1200×630。日本語と英語を別に作る（`og:image`、`twitter:card` は `summary_large_image`） |
| App Store の案内 | `<meta name="apple-itunes-app" content="app-id=…">`。iPhone の Safari で、ページの上に帯が出る（[Apple の説明](https://developer.apple.com/documentation/webkit/promoting-apps-with-smart-app-banners)） |
| 検索のための情報 | ページごとに違う題名と説明、正規アドレス（`canonical`）、`sitemap.xml`、`robots.txt`、アプリの情報（[SoftwareApplication](https://schema.org/SoftwareApplication)。もらっていない評価は書かない） |
| 「見つかりません」のページ | `404.html` を作り、404 を返す（`wrangler.jsonc` の `not_found_handling` を `404-page` にする） |
| アイコン | ブラウザのタブ用と、ホーム画面用（`apple-touch-icon`） |
| アプリの画面 | 実際の画面。中身は架空のデータにする |

## 4. 公開する前の点検

- `npm run build` の最後に点検のスクリプトを動かす。言語・アドレス・画像・リンク切れのどれかが間違っていたら、そこで止める。
- iPhone の幅とパソコンの幅で、Chrome と Safari 系のエンジン（Playwright の WebKit）の両方で開き、画像にして目で見る。

## 5. 見本と、今あるサイト

- 見本は `kajisho5/petacal` の `site/`。ページの先頭の情報は `src/layouts/Base.astro`、点検は `scripts/check.mjs`。
- onsec（Vite）、誠実QRリーダー（Next.js）、Sotto と NoteCue（Python）は、動いているのでそのまま使う。Astro に作り替えるのは、持ち主に頼まれたときだけ。
