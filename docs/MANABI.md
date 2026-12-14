# 情報モラル教材の仕様と公開

更新日 2026-12-15

アプリから低学年・高学年向けの教材をブラウザで開ける。教材の利用には、ブラウザ側でもアプリと同じSupabaseアカウントにログインする。ブラウザは独自にセッションを持ち、接続済みの認証方法を表示する。

- [教材一覧](https://runrun128.github.io/PositiveFinger/manabi/)・[低学年向け](https://runrun128.github.io/PositiveFinger/manabi/lower.html)・[高学年向け](https://runrun128.github.io/PositiveFinger/manabi/upper.html)
- [プライバシーポリシー](https://runrun128.github.io/PositiveFinger/privacy.html)・[お問い合わせ](https://runrun128.github.io/PositiveFinger/contact.html)

## 学習記録

アカウントごとにコース、課題ID、クリア、最高正答率に必要な数値を `pf_learning_progress` に保存する。ログイン済みの本人が `pf_save_learning_progress` 経由で更新する。教材内ポイントはアプリのポイント残高と独立し、回答の本文やブラウザのことばラボの入力文は学習記録として同期しない。[学習記録の定義](../supabase/migrations/202612120001_learning_progress.sql)

## 更新と確認

1. GitHub Pagesの公開元は `codex/manabi-pages` ブランチのルート。アプリ側のソースは [manabi/](manabi/)、[privacy.html](privacy.html)、[contact.html](contact.html)。
2. Supabaseの許可リダイレクトに、上に記載した低学年・高学年のURLをそれぞれ入れる。本番では学習記録のSQLとRedirect URLsは追加済み。
3. `lower.html`・`upper.html` のインラインスクリプトを変更したときは、改行を含むスクリプト本体のSHA-256をContent Security Policyの指定に反映する。
4. 同じアカウントで別ブラウザからクリア記録を取得できること、別アカウントやログアウト後には本人の記録が表示されないことを確認する。
