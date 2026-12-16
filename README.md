# PositiveFinger / ポジティブフィンガー
## Rust開発版（feature/rust-engine）

分岐元は `main` の `1f52e99`。本体とキーボード拡張は `Vendor/PFRust.xcframework` を静的リンクします。通常のXcodeビルドには同梱バイナリを使います。

このブランチの既定はRustです。端末内で正規化した確定文を共通エンジンへ渡し、肯定判定のときだけポイントの候補にします。図鑑の候補はさらにSwiftの形態素解析と辞書で確認します。従来の200文字の切り替えはSwift v2用です。デバッグ画面でRust、v2、compare、legacyを選べます。モードの保存キーは開発版専用です。

### Rustライブラリを更新する場合

XcodeとRust stableを使用します。共通エンジンの場所は既定で `../PositiveFinger-engine` です。別の場所にある場合は環境変数 `PF_ENGINE_DIR` を絶対パスで指定します。

```sh
rustup target add aarch64-apple-ios aarch64-apple-ios-sim x86_64-apple-ios aarch64-apple-darwin x86_64-apple-darwin
bash scripts/build-rust-ios.sh
swift test
```

ライブラリを更新したら、実機のメモで「ありがとう」「嬉しくない」「『最高』」を確定し、検出回数と図鑑の登録語を確認してください。

## 共通の使い方

> ことばが、ごほうびに。

「ありがとう」「おつかれさま」など、日常の前向きな表現に気づくきっかけをつくるiPhone向けキーボードです。入力の確定内容を端末内で判定し、条件を満たすとポイントがたまります。相棒を集めて育てたり、キーボードやホーム画面を着せ替えたりできます。

## 使い方

1. アプリを開き、プライバシー案内を確認し、アカウントを作成またはログインします。
2. iPhoneの「設定 → 一般 → キーボード → キーボード → 新しいキーボードを追加」で **Positive Finger** を選びます。アプリとの集計・設定の共有には「フルアクセスを許可」をオンにします。
3. メモなどで地球儀キーから切り替え、「ありがとう。」を入力・確定します。アプリに戻ると、同期されたポイントや利用状況を確認できます。
4. キーボード内の歯車から入力方式やフィードバックを調整できます。ホーム画面には相棒のウィジェットを追加できます。

## 機能

- 日本語フリック・ローマ字、英字入力、キー内のシフト・絵文字・設定
- 端末内の前向き表現判定、ポイント、1日2件の日替わりミッション、チェックイン
- 20体の相棒ガチャと提供割合の表示、相棒の成長、テーマ・着せ替え、実績
- 今日の一語と、自分が使った辞書内の表現を集めることば図鑑
- 参加を選べるランキング、リンク・QRで招待するフレンドルーム
- 低学年・高学年向けの情報モラル教材、割引券などの提示用チケットの発行デモ

## プライバシー

入力した文章は端末内で判定し、全文や入力履歴は保存・送信しません。Supabaseにはアカウント情報、ポイント、所持アイテムなどの機能に必要なデータを保存します。個人のことば図鑑をオンにした場合は、検出された登録対象語を本人のアカウントに同期します。公開ランキングへの掲載は本人の選択です。[プライバシーポリシー](https://runrun128.github.io/PositiveFinger/privacy.html)

## 開発と配布

- Xcode 26以降、Swift 6.2、iOS 17以降。Xcodeで `PositiveFinger.xcodeproj` を開き、`PositiveFinger` スキームを選びます。
- コアロジックのテストはリポジトリ直下で `swift test` を実行します。実機とTestFlightの手順は[実機・配布ガイド](docs/DEVICE_RUN.md)を参照してください。
- かな漢字変換は同梱のazooKey v3.1.1と変換辞書を使用します。前向き表現の判定には、加工した東北大学の日本語評価極性辞書と独自語彙を使用します。出典と配布に関する確認状況は[第三者ライセンスと出典](THIRD_PARTY_NOTICES.md)に記載しています。

## ドキュメント

| 内容 | 文書 |
| --- | --- |
| 機能仕様、データの扱い、システム構成 | [現行仕様](docs/SPEC.md) |
| ポイント、相棒、デモチケット、運営 | [報酬と運営](docs/REWARDS_AND_AI.md) |
| iPhone、Xcode、TestFlight | [実機・配布ガイド](docs/DEVICE_RUN.md) |
| Supabase、招待、ログイン | [リリース手順](docs/FRIEND_ROOMS_AND_AUTH_RELEASE.md)・[外部ログイン](docs/SOCIAL_LOGIN_SETUP.md) |
| Web教材と学習記録 | [情報モラル学習](docs/MANABI.md) |
| 全国情報コンテスト | [提出・デモ説明](docs/CONTEST_SUMMARY.md) |
| 以前の設計・検証資料 | [v0.4計画](docs/PLAN_v0.4.md)・[Phase 6検証記録](docs/PHASE6_VERIFICATION.md) |

お問い合わせは [cango.office@gmail.com](mailto:cango.office@gmail.com) または[お問い合わせページ](https://runrun128.github.io/PositiveFinger/contact.html)へ。
