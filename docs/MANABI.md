# 情報モラル学習の公開

アプリのホームから「低学年向け」と「高学年向け」をブラウザで開きます。教材を使うには、Webで初回にアプリと同じ方法でログインします。

1. PositiveFinger リポジトリの GitHub Pages の公開元は `codex/manabi-pages` ブランチの `/(root)` です。公開用ブランチには `docs/manabi/`、`docs/privacy.html`、`docs/contact.html` に対応するファイルを配置します。`/manabi/` がコース一覧、`/privacy.html` がプライバシーポリシー、`/contact.html` がお問い合わせです。アプリ内のリンクは `https://runrun128.github.io/PositiveFinger/` を基準にしています。
2. 本体と同じ Supabase プロジェクトに `supabase/migrations/202612120001_learning_progress.sql` を適用します。本番にはSQL Editorで適用済みのため、CLIで次回デプロイするときはこの番号を適用済みとして管理してください。
3. Supabase Auth の Redirect URLs に次の2件を追加します。既存のアプリ用 `positivefinger://auth/callback` も一覧に残します。
   - `https://runrun128.github.io/PositiveFinger/manabi/lower.html`
   - `https://runrun128.github.io/PositiveFinger/manabi/upper.html`
4. 公開URLで、アプリと同じアカウントを使って受講します。別ブラウザでも同じクリア記録が出ること、別アカウントでは表示されないこと、ログアウト後は教材を開けずログイン画面に戻ることを確認します。

クラウドに送る学習記録は、アカウントID、コース、課題ID、クリア・最高正答率に必要な数値です。教材内ポイント、ことばラボの入力文、回答の本文はクラウド同期の対象外です。学習用ポイントとアプリの残高は別々に管理します。

`lower.html` または `upper.html` のインライン JavaScript を変更するときは、同ファイルの Content Security Policy に記載した SHA-256 を更新してください。HTMLの `<script>` と `</script>` の間にある改行を含めて計算します。
