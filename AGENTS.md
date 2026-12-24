# runway

Apple アプリ（iPhone・iPad・Apple Watch・Mac）を Mac なしで作って出すための共通基盤です。

**Apple のアプリを作る・TestFlight に送る・App Store に出す作業では、最初に `docs/playbook.md` を全部読んでください。**
**iPad は横向きを基本に設計します。** 縦向きも必ず作ります。デザインの絵も App Store の画面写真も、iPad は横向きで作ります（詳しくは `docs/playbook.md` の 0 と 5）。
**iPhoneアプリの紹介・サポート・プライバシーポリシーのページは、アプリごとに `アプリ名.seventh-well.com` に置きます**（詳しくは `docs/playbook.md` の 3-3）。この置き場所の決まりは iPhoneアプリだけのもので、MacやWindowsのアプリには当てはめません。**サイトは Astro で作ります**（日本語と英語の分け方、入れる物は `docs/notes/site.md`）。

App Store の自動登録の実物は `templates/appstore/` にあります。個人の情報と鍵は Secrets にあり、ファイルには書きません。
