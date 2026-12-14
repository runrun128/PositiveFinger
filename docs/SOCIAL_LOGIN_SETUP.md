# Apple・Googleログインとアカウント連携

更新日 2026-12-15

メールでの登録・ログインが基本。iOSには `ASWebAuthenticationSession` とPKCE（S256）を使うOAuthログイン・連携処理があり、セッションはKeychainで管理する。Google・AppleのボタンはSupabase側で有効な場合に表示する。iOSのリダイレクトURLと手動連携設定は本番で追加済み。Google・Appleはプロバイダー側の登録と実機での通し確認を済ませてから利用案内する。

## 接続手順

1. Supabase AuthのRedirect URLsに `positivefinger://auth/callback` を登録する。教材の[既存の戻り先](MANABI.md)も含める。
2. GoogleまたはApple側のOAuth設定に、Supabaseのプロバイダー画面が案内するHTTPSコールバックを登録する。クライアント情報と秘密キーはSupabaseのプロバイダー設定に入力する。
3. **Google** はOAuth同意画面とWebクライアントを設定し、SupabaseのGoogleプロバイダーを有効にする。[Supabase公式](https://supabase.com/docs/guides/auth/social-sign-in/auth-google)
4. **Apple** はWeb向けのSign in with Apple用Services ID、ドメイン、戻り先、クライアントシークレットを設定し、SupabaseのAppleプロバイダーを有効にする。シークレットには更新期限がある。[Supabase公式](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple)
5. 既存アカウントへの手動連携には **Allow manual linking** を使う。先に既存アカウントへログインし、そのアカウントから連携を開始する。[Supabase公式](https://supabase.com/docs/guides/auth/auth-identity-linking)

LINEは `custom:line` を使用する任意の接続。現行構成では無効。接続する場合は、LINE DevelopersとSupabaseのカスタムOAuth/OIDCでコールバック・必要なクレームを確認し、接続確認後にiOS側の `PFLineLoginEnabled` を有効にする。[Supabase公式](https://supabase.com/docs/guides/auth/custom-oauth-providers)

## 検証

新規登録、再ログイン、認証キャンセル、アプリ復帰、同じアカウントの連携前後でのデータ継続、別アカウントへの誤連携がないことをテスト用アカウントで確認する。教材Webを使う場合はブラウザ側のログインも確認する。
