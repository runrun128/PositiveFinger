# iPhone実機とTestFlight

更新日 2026-12-15

## 実機で動作確認する

1. Xcode 26以降を入れたMacで、このリポジトリの最新の配布対象コミットを取得する。`PositiveFinger.xcodeproj` を開いて `PositiveFinger` スキームを選び、パッケージの解決を待つ。
2. 本体、`PositiveFingerKeyboard`、`PositiveFingerWidget` の Signing & Capabilities で配布元のTeamを選ぶ。3ターゲットでApp Group `group.jp.nichinan.PositiveFinger` を使う。
3. iOS 17以降のiPhoneを接続し、Xcodeで端末を選んでRunする。ターミナルから実機向けにビルドする場合は `bash scripts/build-iphone.sh` を使う。複数の端末がつながっている場合は第1引数にUDIDを指定できる。既定の生成先は `.build/device-run/Build/Products/Debug-iphoneos/PositiveFinger.app`。
4. iPhoneの設定で **Positive Finger** キーボードを追加し、アプリとのデータ共有を確認する場合はフルアクセスを許可する。

旧iPhone 8（iOS 16）での起動記録はazooKey 2.2.3時代のもの。現行の動作対象はiOS 17以降で、画像カタログを除外した旧手順は現行ビルドに適用しない。

## 担当者のMacで配布する

配布担当者はGitHubから配布対象のコミットを取得し、配布用Teamで署名する。App Store Connectで新しいビルド番号を使う。現在のプロジェクト設定値はバージョン1.0、ビルド9。アップロード済みの番号はApp Store Connect側で確認する。

Xcodeの **Product → Archive → Distribute App → App Store Connect** からアップロードできる。リポジトリの[配布スクリプト](../scripts/testflight.sh)も使用できる。

```sh
bash scripts/testflight.sh export  # build/export に書き出し
bash scripts/testflight.sh upload  # App Store Connect にアップロード
```

スクリプトはプロジェクトで使う配布Teamを指定し、本体・拡張のentitlementsを使って再署名する。同名のアーカイブと選択したモードの出力ディレクトリは実行時に作り直される。

アップロードして処理が完了したら、App Store ConnectのTestFlightでビルドをテスターのグループに追加する。外部グループへの初回配布にはTestFlightの審査がある。[AppleのTestFlight手順](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)

## 配布ビルドで確認すること

- 新規登録、メール確認、ログイン、ログアウト、本人のアカウント削除
- メモで分割確定、同文の再確定、かな連打、シフトと大文字、絵文字、歯車、機密欄での挙動
- ことばポイント同期、図鑑の同期オン・オフ、ガチャと提供割合、相棒の成長、ウィジェット
- 別アカウントから招待リンクで参加、期限切れ・再発行、日替わりミッションの達成・受取
- ブラウザの教材ログイン、アプリでのチケット発行、運営スタジオでのコード検索
- 起動ロゴと音、視差効果を減らす設定、ライト／ダーク表示

配布前に[同梱素材のライセンス確認状況](../THIRD_PARTY_NOTICES.md)も参照する。
