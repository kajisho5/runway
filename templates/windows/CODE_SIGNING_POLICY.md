<!--
  SignPath Foundation の決まりで、ホームページ（README）とダウンロード／リリースのページに
  「Code signing policy」という見出しの説明を載せる必要がある。この雛形をリポ直下に置き、
  README とリリースの説明から「Code signing policy」としてリンクする。
  <...> の部分を書き換える。人の名前は GitHub のアカウント名へのリンクにする。
-->
# Code signing policy

Free code signing provided by [SignPath.io](https://about.signpath.io), certificate by [SignPath Foundation](https://signpath.org).

Windows release files of <PROJECT NAME> are built from this repository by GitHub Actions
(`.github/workflows/windows-sign.yml`) and signed through SignPath.
Only files built from the source code in this repository are signed.

## Team roles

| Role | Members |
|---|---|
| Committers and reviewers | [<GITHUB ACCOUNT>](https://github.com/<GITHUB ACCOUNT>) |
| Approvers | [<GITHUB ACCOUNT>](https://github.com/<GITHUB ACCOUNT>) |

Every signing request is approved manually by an approver.
All team members use multi-factor authentication for GitHub and SignPath.

## Privacy policy

This program will not transfer any information to other networked systems unless specifically requested by the user or the person installing or operating it.
