# フレンドルーム・デイリーミッション・認証の反映

## 本番の反映状況（2026-12-13）

- ガチャ10種化と招待・デイリーミッションのSQLを本番SQL Editorで適用済みです。フレンドルームとミッションの関数、およびガチャへの新キャラ追加を読み取りで確認しました。
- `positivefinger://auth/callback` を追加し、Allow manual linking を有効にしました。Google・AppleはOAuth設定が未完了です。
- 招待ページは `codex/manabi-pages` のコミット `9a52a49` で公開済みです。

## Supabase

- ステージングで `supabase/migrations/202612130001_friend_rooms_daily_missions.sql` を適用後、2つのアカウントで作成・招待・退出を確認する。フレンドルームは参加者だけが閲覧でき、招待を再発行すると古いリンクは無効になる。
- ガチャは既存の `pf_action` を使う。本番の `pg_get_functiondef('public.pf_action(text,uuid,text)'::regprocedure)` に相棒10種が含まれているか確認する。6種のままなら `202612110001_more_characters.sql` の適用状況を確認する。
- Authentication → Sign In / Providers で、Google・AppleのOAuthクライアント情報を設定して有効にする。既存アカウントにログイン方法を追加する場合は同じ画面の **Allow manual linking** を有効にする。
- Authentication → URL Configuration の Redirect URLs に `positivefinger://auth/callback` を追加する。既存の教材向けURLは保持する。Google・Apple側の戻り先にはプロバイダー画面に表示される Supabase の HTTPS コールバックを使う。
- メール認証後に `localhost` へ遷移する場合は、URL Configuration の Site URL を確認する。メール確認後の案内が表示される公開ページを設定する。
- アカウント削除は既存の `delete-account` Edge Function を使う。テスト用アカウントを作成し、削除後に再ログインできないことと、参加情報と所有ルーム、学習記録が削除されることを確認する。

## 招待ページとiPhone

- `docs/friend-invite.html` を GitHub Pages の公開元ブランチ `codex/manabi-pages` のルートに置く。招待リンクとQRは `https://runrun128.github.io/PositiveFinger/friend-invite.html` を開く。
- iPhoneでリンクから参加画面を開く。端末でアプリが開けない場合は、招待ページに表示されるコードをアプリの「招待から参加」に貼る。
- XcodeでiOS本体とキーボード拡張をビルドし、メモで歯車、配列変更、かな連打、英字の大文字を確認する。連打併用時は同じかなキーを続けて押すと母音が順に変わり、短く間を空けると同じ文字を続けて入力できる。
- 達成前・受け取り可能・受取済みの3状態と、同じアカウントでミッションが2件から増えないことを確認する。

## ホーム画面ウィジェット

- Xcodeのターゲット `PositiveFingerWidget` で、本体・キーボードと同じ配信用Teamと、App Group `group.jp.nichinan.PositiveFinger` を使用します。初回の配信では、ウィジェットのBundle ID `jp.nichinan.PositiveFinger.PositiveFingerWidget` に対応する署名を確認してください。
- iPhoneでインストール後に本体を一度開きます。ホーム画面を長押しして「ウィジェットを追加」から「ポジティブフィンガーの相棒」を選びます。
- 小サイズは相棒と今日の検出回数、中サイズは「きょうの一語」も表示します。相棒を変更した後に表示が追従することと、ウィジェットをタップして「相棒ずかん」が開くことを確認します。表示更新のタイミングはiOSが調整します。
