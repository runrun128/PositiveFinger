# Supabase Edge Functions

更新日 2026-12-15

## 本人によるアカウント削除

[`delete-account`](delete-account/index.ts) は、`POST` のアクセストークンをSupabase Authで検証し、認証された本人のアカウントを削除する。削除対象IDは検証したセッションから取得する。サービスロールキーはサーバーの環境変数で管理する。

アプリの「マイページ → アカウントを削除」から呼び出される。Authユーザーを削除すると、外部キーのカスケード設定に従ってプロフィール、通常残高、ポイント台帳、所持品、参加情報、学習記録、ことば図鑑、デモ券などの本人に紐づくデータが削除される。管理者の削除・凍結・プレイデータリセットは [運営用RPC](../migrations/202612140003_admin_studio.sql) が担当する。

## デプロイと確認

対象のSupabaseプロジェクトにCLIをリンクした上で実行する。

```sh
supabase functions deploy delete-account
```

デプロイ後は専用テストアカウントで動作を確認する。削除後にログインできないことと、対象アカウントのプロフィール、フレンド所属・所有ルーム、学習記録、図鑑、チケットが残っていないことを確認する。[Supabase公式のデプロイ手順](https://supabase.com/docs/guides/functions/quickstart)

[現行仕様](../../docs/SPEC.md)・[リリース手順](../../docs/FRIEND_ROOMS_AND_AUTH_RELEASE.md)
