# PositiveFinger v0.4 実装方針

> この文書は v0.4 の設計・開発計画です。当時の検討内容を保存しています。現在の仕様は[現行仕様](SPEC.md)、ポイントと運営の仕様は[報酬・チケット・運営の仕様](REWARDS_AND_AI.md)を参照してください。

対象: プライバシー同意 / ポイントショップ（称号・キャラクター・着せ替え）/ キーボードテーマ / PositiveJudgeSwift 統合

この文書は実装前の現状確認と方針提案です。ここではコードを変更せず、承認後に段階実装します。

## 決定事項（2026-12-10）

- 実装は Phase 1（同意）から開始する。
- 「着せ替え」は **ルーム（アプリ背景・飾り）＋キーボードテーマ** とする。キーボードは着せ替えカテゴリ内のサブタブに置く。
- PositiveJudge の外部辞書は **アプリに同梱** する。同梱前に東北大学評価極性辞書のライセンス・再配布条件を確認する。
- 同意バージョンは 1 から開始し、既存 `pf_privacy_consent_v1` は version 1 として移行する。

## 実装状況

- [x] Phase 1: 同意（`PrivacyConsent`, `PrivacyConsentView`, 起動ゲート, キーボード側ガード, 設定内ポリシー導線）
- [x] Phase 1: `debug()` の危険なログゲート名を修正
- [x] Phase 2: データ基盤（カタログ、購入・装備・実績・履歴 RPC、Snapshot 拡張）
- [x] Phase 3: ショップ UI（おすすめ／称号／キャラ／着せ替え／所持、購入確認、履歴）
- [x] Phase 4: キーボードテーマ（仕様、プレビュー、保存・適用、角丸 Environment 化、柄画像）
- [x] Phase 5: PositiveJudge 統合（端末内エンジン、legacy/compare/v2、比較カウンタ）
- [ ] Phase 6: 検証・TestFlight（Xcode 26 / 実機 / Supabase 適用 / ライセンス・ポリシー URL）

### 追加ファイル

- `PositiveFinger/PrivacyConsent.swift`, `PrivacyConsentView.swift`
- `PositiveFinger/PositiveShopView.swift`
- `PositiveFinger/KeyboardThemeCatalog.swift`
- `PositiveFinger/PositiveJudgeEngine.swift`, `PositiveJudgeLexicon.swift`, `PositiveJudgeAdapter.swift`
- `supabase/migrations/202612100001_shop_foundation.sql`

### 未検証

- 現環境は Xcode 15.3 / Swift 5.10 のため、azooKey v3.1.1 を含むアプリ本体・キーボード拡張はビルドできない。`swift test`（24件）と `swiftc -parse`、iOS 17.4 SDK での型チェック（azooKey依存ファイルをスタブ化）のみ実施済み。
- Supabase マイグレーションは未適用。SQL テストは未実行。
- キーボードテーマの実機反映、角丸、柄、数字キー色は未確認。
- PositiveJudge の判定精度比較は未実施（比較カウンタのみ実装）。
- 東北大学評価極性辞書を同梱する場合のライセンス確認が未完了。

---

## 0. 調査で確定した事実

- アプリ本体はログイン必須。未ログイン時は `welcome`、ログイン後 `pf_bootstrap` でウォレット・インベントリ・プロフィールを取得する。
- ポイント付与・ガチャ・交換・イベントは Supabase の `pf_action` RPC が正であり、端末内 `PositiveActivityStore` はミラーとキーボード共有用キャッシュ。
- 既存の交換所は `sky`（背景 100pt）と `wordfriend`（称号 50pt）の 2 種類だけ。ガチャは 25pt、6 キャラクター。
- 既存の「着せ替え」は `pf_profiles.background` / `title` と `snapshot.selectedBackground` / `selectedTitle` の 2 値のみ。
- キーボードは azooKey v3.1.1。テーマは `ThemeIndexManager` が App Group コンテナの `themes/` に保存し、`KeyboardViewController.viewWillAppear` → `setupKeyboardView` で毎回読み直す。
- `SharedStore.appGroupKey` は `group.jp.nichinan.PositiveFinger` で、`PositiveActivityStore` と同じ App Group。
- キーの角丸は `KeyBackground.swift` に `cornerRadius: 6` 固定。`ThemeData` に角丸項目はない。
- `PositiveJudgeSwift` は CLI 用 executable。macOS 13 のみ、トップレベルにグローバル変数、`Process` と `URLSession` を含み、東北大学辞書を既定で外部取得する。iOS ライブラリとしてはそのまま使えない。
- `PositiveJudgeSwift/NOTICE.txt` は実質空。元 Python 版のライセンス表記がなく、このまま同梱・配布するのは危険。
- プライバシー同意は `PositiveFingerHomeView` に `@AppStorage("pf_privacy_consent_v1")` があるだけで、画面・分岐・バージョン管理のどこにも使われていない。
- 現在の azooKey 移行は commit `93a348c` 済み。作業ツリーは `sites/` 以外クリーン。

---

## 1. プライバシー監査

### 1.1 説明と実装が一致している点

- 入力文は `points.json` に保存されない。保存するのは検出回数・日別回数・設定・残高・所有・クエスト・ソルト付き短期ハッシュのみ。テストでも JSON に本文が含まれないことを検証している。
- クラウドへ送るのは「表現を検出した」という UUID とアクション名・アイテム ID・プロフィール設定だけ。本文は送らない。
- 判定は端末内。`PositiveEngine` はメモリ上の文字列を照合するだけで、永続化しない。
- 機密入力（secureTextEntry / password / newPassword / oneTimeCode / creditCardNumber）は解析しない。
- `PrivacyInfo.xcprivacy` はアプリ・拡張の双方に存在する。

### 1.2 修正が必要な点

1. **同意画面が未実装**。`pf_privacy_consent_v1` は宣言だけで、初回起動時に何も表示されない。
2. **同意前でもキーボード検出が動く**。キーボード拡張はアプリ起動と独立して動くため、App Group の同意状態を `PositiveKeyboardTracker` でも確認する必要がある。
3. **ポリシー本文・更新バージョン・再同意の仕組みがない**。bool 1 個では更新時に再同意できない。
4. **`PositiveJudgeSwift` の既定辞書取得**。有効化すると起動時に東北大学辞書へ通信する。入力文は送らないが、新しい通信先・通信タイミング・辞書ライセンスが発生する。v0.4 では外部取得を無効化し、同梱語彙のみで動かす。
5. **azooKey の `debug()` ゲート名が逆**。`#if POSITIVE_FINGER_UNSAFE_LOGGING_DISABLED` の中で `print` する実装で、現在このフラグは未定義のためログは出ないが、名前が危険。誤って定義すると本文が Console に出る。`POSITIVE_FINGER_UNSAFE_LOGGING_ENABLED` に改名するか、関数本体を削除する。
6. **プライバシー説明の文面**は「入力文を外部に送りません」で正しいが、同意画面用に「Supabase に保存する運営必要データ」を具体的に列挙する必要がある。

### 1.3 同意画面に表示する内容（案）

- 入力した文章は外部サーバーへ送信しない・保存しない。
- 判定は端末内で行う。
- Supabase に保存するのは、利用者 ID、メールアドレス（認証）、ニックネーム、ポイント残高、購入・獲得履歴、所有アイテム、設定（称号・背景・キーボードテーマ・ランキング参加）のみ。
- 入力内容を運営が閲覧することはない。
- 機密入力欄は解析しない。
- ポリシー改定時は再同意をお願いする場合がある。
- ボタンは「同意する」のみ。ポリシー全文へのリンクを併設する。

---

## 2. 基本設計

### 2.1 原則

1. **ポイント・購入の正はサーバー**。端末内残高は表示とキーボード共有のためのミラー。
2. **購入は 1 リクエスト 1 回だけ**。`request_id` の再利用で二重消費を防ぐ。既存 `PositiveCloud.perform` の pending UUID 方式を踏襲する。
3. **カタログはサーバー配信 + 同梱フォールバック**。将来アイテムを追加してもアプリ更新なしで表示できる。オフライン時は同梱カタログで閲覧のみ。
4. **既存 ID を壊さない**。`sky` / `wordfriend` / `momo`〜`peach` はそのままカタログに移行する。
5. **判定エンジンは即時削除しない**。`legacy` / `compare` / `v2` の 3 モードで比較し、ポイント付与は検証期間中 `legacy` を正とする。
6. **入力体験を止めない**。判定は確定時のみ、短文は同期・長文は安全側で `legacy` にフォールバックする。

### 2.2 データの流れ

```
[キーボード] 確定テキスト（メモリのみ）
    → 同意確認（App Group）
    → 判定エンジン（legacy / v2）
    → PositiveActivityStore.recordDetection（本文は保存しない）
    → クラウド送信は UUID のみ
        → pf_action('expression') → pf_wallets / pf_ledger
[アプリ] pf_bootstrap
    → カタログ・残高・所有・実績・プロフィール
    → ショップ表示
    → 購入確認 → pf_purchase(item, request) → 残高減算 + 所有 + 履歴
    → 適用 → pf_equip(slot, item) → プロフィール更新 + 端末ミラー
[キーボードテーマ] アプリが ThemeIndexManager に保存・選択
    → App Group の themes/ と index.json
    → キーボードが viewWillAppear で読み直す
```

---

## 3. 同意フロー

### 3.1 保存形式

`PositiveFinger/PrivacyConsent.swift`（新規、アプリ・キーボード双方に追加）

```swift
enum PrivacyConsent {
    static let currentVersion = 1
    static let versionKey = "pf_privacy_consent_version"
    static let acceptedAtKey = "pf_privacy_consent_accepted_at"
    static let legacyKey = "pf_privacy_consent_v1"
    static let policyInfoKey = "PFPrivacyPolicyURL"

    static var defaults: UserDefaults? { UserDefaults(suiteName: PositiveActivityStore.appGroupID) }
    static func acceptedVersion() -> Int
    static func isAccepted() -> Bool
    static func accept()
}
```

- 既存の `pf_privacy_consent_v1 == true` は version 1 として移行する。
- 将来ポリシーを実質変更したときだけ `currentVersion` を上げ、未一致なら再同意画面を出す。
- 保存先は App Group。キーボードからも同じ値を見る。

### 3.2 画面遷移

`PositiveFingerLaunchView` の起動動画終了後、`PositiveFingerHomeView` の手前に全画面で `PrivacyConsentView` を出す。

- 未同意: `PrivacyConsentView` のみ。ログイン画面・ホームには進めない。
- 同意済み: 従来どおり `welcome` / `connectionScreen` / `nicknameSetup` / `appTabs`。
- ポリシー画面は `NavigationStack` 内の全文表示 + `PFPrivacyPolicyURL` があれば Safari リンク。
- 「同意しない」でアプリを終了させる必要はない。未同意のままでは利用できない旨を表示する。

### 3.3 キーボード側

`PositiveKeyboardTracker.processCommittedText` の先頭に `guard PrivacyConsent.isAccepted() else { return false }` を追加。

- 入力・変換・削除はそのまま動く。検出・ポイント・フィードバックだけ止める。
- フルアクセス未許可で App Group が読めない場合も未同意扱い（安全側）。
- 必要ならヘッダーに「アプリで利用開始の同意が必要です」を 1 回だけ出す。ただし入力の邪魔をしない。

---

## 4. データモデル

### 4.1 Supabase 追加マイグレーション

新規: `supabase/migrations/202612100001_shop_catalog.sql`

```sql
alter table public.pf_profiles
  add column if not exists equipped_character text not null default 'momo',
  add column if not exists favorite_character text not null default 'momo',
  add column if not exists equipped_outfit text not null default 'paper',
  add column if not exists equipped_title text not null default 'none',
  add column if not exists equipped_keyboard_theme text not null default 'default';

alter table public.pf_ledger
  add column if not exists kind text not null default 'legacy',
  add column if not exists item_id text;

create table if not exists public.pf_catalog (
  item_id text primary key,
  category text not null check (category in ('title','character','outfit','keyboard_theme')),
  name text not null check (char_length(name) between 1 and 40),
  description text not null default '',
  cost integer not null default 0 check (cost between 0 and 100000),
  rarity text not null default 'common' check (rarity in ('common','rare','epic','legendary')),
  asset text not null default '',
  sort integer not null default 0,
  active boolean not null default true,
  achievement_rule jsonb,
  created_at timestamptz not null default now()
);
```

- `pf_inventory` は既存のまま。非消費アイテムは `quantity = 1`、キャラクターのガチャ重複は従来どおり加算。
- `pf_ledger.kind`: `expression` / `gacha` / `exchange` / `purchase` / `achievement` / `admin_test` / `other`。
- `pf_ledger.item_id`: 購入・ガチャ・交換・実績の対象。
- 既存行のバックフィル:
  - `reason = 'expression'` → `kind = 'expression'`
  - `reason = 'gacha'` → `kind = 'gacha'`（item_id は当時の prize が reason に入っているため別途）
  - `reason in ('sky','wordfriend')` → `kind = 'exchange'`, `item_id = reason`
  - それ以外 → `kind = 'other'`
- `pf_leaderboard` は `reason = 'expression'` のままでも動くが、`kind = 'expression'` に寄せる。

### 4.2 RPC

#### `pf_purchase(p_item text, p_request uuid)`

1. `pf_require_user()`、ウォレットを `for update`。
2. 同じ `request_id` が既にあれば、`kind='purchase'` かつ `item_id` 一致を確認して `duplicate=true` を返す。内容が違えば例外。
3. `pf_catalog` から `active` な行を取得。存在しなければ例外。
4. `cost <= 0` は購入不可（無料アイテムは初期所有で扱う）。
5. 既に `pf_inventory` にあれば課金せず `owned=true` を返す。
6. `balance < cost` なら例外（残高不足）。
7. `pf_wallets.balance -= cost`、`pf_inventory` に insert（`on conflict do nothing`）、`pf_ledger(kind='purchase', item_id, reason='purchase', amount=-cost)` を insert。
8. `{balance, item, duplicate, owned}` を返す。

#### `pf_equip(p_slot text, p_item text)`

- `slot in ('character','favorite','outfit','title','keyboard_theme')`。
- デフォルト ID（`momo` / `paper` / `none` / `default`）は所有なしで許可。
- それ以外は `pf_inventory` に存在することを確認。
- `pf_profiles` の該当列を更新。`outfit` は旧 `background`、`title` は旧 `title` にもミラーする。
- 更新後の profile を返す。

#### `pf_claim_achievement(p_id text, p_request uuid)`

- `pf_catalog.achievement_rule` を持つ称号だけ対象。
- 既に所有なら `duplicate=true`。
- ルールはサーバーで既知の type のみ評価する（任意 SQL は実行しない）。
  - `{"type":"expression_count","gte":1}`
  - `{"type":"expression_count","gte":100}`
  - `{"type":"streak","gte":7}`
  - `{"type":"checkin_count","gte":30}`
- 条件を満たせば `pf_inventory` に insert、`pf_ledger(kind='achievement', amount=0, item_id)` を記録。
- ポイント称号は `pf_purchase` を使う。実績称号は `pf_claim_achievement` を使う。

#### `pf_bootstrap()` の拡張

返却 JSON に追加:

- `catalog`: `active` な `pf_catalog` 全件（`sort` 順）
- `achievements`: `achievement_rule` 付きカタログ + `owned` / `unlocked`
- `profile`: 新カラム（`equipped_character`, `favorite_character`, `equipped_outfit`, `equipped_title`, `equipped_keyboard_theme`）をそのまま含める

履歴は bootstrap を重くしないため、別 RPC `pf_history()`（直近 50 件）にする。

#### 既存 RPC の扱い

- `pf_action('gacha')` は維持。prize の 6 キャラはカタログに存在させる。
- `pf_action('exchange')` は互換のため残す。新 UI は `pf_purchase` に統一し、`sky` / `wordfriend` もカタログ購入で取得できるようにする。両 RPC とも `pf_inventory` を確認するため二重取得しない。
- `pf_update_profile` は名前・ランキング用に残し、背景・称号の検証は `pf_catalog` と `pf_inventory` を参照する形へ変更する。新 UI は `pf_equip` を使う。
- `pf_admin_grant` はそのまま。`kind='admin_test'` を付与する。

### 4.3 カタログ初期案（価格は調整前提）

| category | item_id | 名前 | cost | rarity | 入手 |
|---|---|---|---:|---|---|
| title | `title_none` | 表示しない | 0 | common | 初期 |
| title | `wordfriend` | ことばの友 | 50 | common | ポイント |
| title | `title_first_word` | はじめの一歩 | 0 | common | 実績: 初検出 |
| title | `title_100_words` | ことばの探求者 | 0 | rare | 実績: 100 回 |
| title | `title_7_days` | 七日つづき | 0 | rare | 実績: 7 日 |
| title | `title_1000_words` | ことばの灯火 | 0 | epic | 実績: 1000 回 |
| title | `title_star` | 星のまたたき | 200 | epic | ポイント |
| character | `momo` | もも | 0 | common | 初期 |
| character | `soda` | ソーダ | 150 | common | ポイント / ガチャ |
| character | `lemon` | レモン | 150 | common | ポイント / ガチャ |
| character | `mint` | ミント | 200 | rare | ポイント / ガチャ |
| character | `lilac` | ライラック | 200 | rare | ポイント / ガチャ |
| character | `peach` | ピーチ | 300 | epic | ポイント / ガチャ |
| outfit | `paper` | いつものクリーム | 0 | common | 初期 |
| outfit | `sky` | ソーダの空 | 100 | common | ポイント |
| outfit | `sunset` | 夕焼けの部屋 | 150 | rare | ポイント |
| outfit | `forest` | 森のこもれび | 160 | rare | ポイント |
| keyboard_theme | `kbd_default` | いつものキーボード | 0 | common | 初期 |
| keyboard_theme | `kbd_soda` | ソーダ | 120 | common | ポイント |
| keyboard_theme | `kbd_sakura` | さくら | 200 | rare | ポイント |
| keyboard_theme | `kbd_night` | よるのしずく | 250 | epic | ポイント |

### 4.4 クライアント側 `Snapshot` 拡張

`PositiveActivityStore.Snapshot` に追加:

```swift
var ownedItems: Set<String> = []
var equippedCharacter = "momo"
var favoriteCharacter = "momo"
var equippedOutfit = "paper"
var equippedTitle = "none"
var equippedKeyboardTheme = "default"
var recentAcquisitions: [Acquisition] = []
var judgeSamples = 0
var judgeDisagreements = 0
```

移行:

- `ownedItems` が空なら `collection.keys` と `exchanges` の和を入れる。
- `equippedCharacter` は旧 `equipped` から。
- `equippedOutfit` は旧 `selectedBackground` から。
- `equippedTitle` は旧 `selectedTitle` から。
- 旧フィールドは読み書き互換のため残す。新規書き込みは新フィールドへ。

`applyCloudState` を拡張:

```swift
func applyCloudState(
  balance: Int,
  inventory: [String: Int],
  equippedCharacter: String,
  favoriteCharacter: String,
  equippedOutfit: String,
  equippedTitle: String,
  equippedKeyboardTheme: String
)
```

- 所有判定は `inventory.keys` を `ownedItems` に入れる。
- キャラクターの `collection` は従来どおり数量を保持。
- 未所有の適用値はデフォルトへ戻す。

`setCloudAccount` のリセット対象に新フィールドも追加。

---

## 5. ショップ UI

### 5.1 タブ構成

既存の 5 タブを維持し、「交換所」を「ショップ」に改名。

- おすすめ: 未所有・セール・新着を横断表示。
- 称号: 実績 / ポイント / 所有済みでセクション分け。レアリティバッジ。
- キャラクター: 所持一覧、お気に入り、ガチャへの導線。
- 着せ替え: サブフィルタ「ルーム」「キーボード」。
- 所持アイテム: 所有一覧、適用中、購入・獲得履歴。

### 5.2 購入確認

- カードの「購入する」→ 確認シート。
- 表示: プレビュー、名前、説明、必要ポイント、購入後残高。
- 残高不足: ボタン無効 + 「あと N pt」。
- 所有済み: 「適用する」に変わる。再課金しない。
- 二重タップ: `cloud.busy` と `purchasingItemID` で全購入ボタンを無効化。
- 通信不明: pending request を保持し、再試行時に同じ UUID を使う。既存 `perform` の方式を `pf_purchase` にも適用する。

### 5.3 履歴

- `pf_history()` で直近 50 件を取得。
- 表示: 日時、種別（購入 / ガチャ / 実績 / 交換）、アイテム名、増減ポイント。
- 入力文は履歴に含めない。

---

## 6. 称号・キャラクター・着せ替え

### 6.1 称号

- ポイント称号: `pf_purchase` → 所有 → `pf_equip('title', id)`。
- 実績称号: `pf_claim_achievement` → 所有 → 自動で「受け取り可能」表示 → 適用。
- ホームのバッジ、マイページ、ランキング表示に反映。
- レアリティ色はカタログの `rarity` から決める。

### 6.2 キャラクター

- 直接解放: `pf_purchase`。ガチャ: 既存 `pf_action('gacha')`。
- 所持一覧は `inventory` のキャラ ID と `collection` の数量。
- お気に入り: `pf_equip('favorite', id)`。ホーム表示は `equippedCharacter`。
- 将来の表情・リアクション:
  - カタログ `asset` を `character.momo.idle` のようなキーにする。
  - 端末側は `CharacterReaction`（idle / happy / celebrate / thinking）を enum で持ち、画像がなくてもベクター描画でフォールバック。
  - 検出時に `happy`、購入時に `celebrate` を再生する拡張ポイントだけ用意し、v0.4 では idle/happy のみ。

### 6.3 着せ替え

- v0.4 の「着せ替え」は **ルーム（アプリ背景・飾り）** を指す。
- キーボードテーマは同じ「着せ替え」カテゴリ内のサブタブに置く。
- `equippedOutfit` をホーム・ずかん・ショップの背景に適用。
- 所持一覧からいつでも変更可能。`paper` に戻す「デフォルトに戻す」を常設。
- 旧 `sky` は `outfit` の `sky` として移行。

---

## 7. キーボードテーマ

### 7.1 実現できる範囲

azooKey の `ThemeData` で直接表現できるもの:

- 背景色
- 背景画像（`picture`）
- 文字色
- 通常キー色
- 記号・数字・機能キー色（`specialKeyFillColor`）
- 押下色
- 枠線色・太さ
- 影
- フォント太さ

追加パッチが必要なもの:

- キーの角丸: `KeyBackground.swift` の固定 6 を Environment 値に置き換える。
- 数字キー専用色: まず `specialKeyFillColor` に割り当て、実機でフリック数字タブの見え方を確認。必要なら該当 KeyModel に専用色を追加する。
- 背景の柄: ドット・グリッド・波を `UIGraphicsImageRenderer` で生成し、`ThemeIndexManager.saveTheme` の `picture` として保存する。写真ライブラリは v0.4 では使わない（権限・プライバシー・審査を増やさないため）。

### 7.2 テーマ定義

```swift
struct KeyboardThemeSpec: Codable, Identifiable {
    let id: String
    let name: String
    let backgroundColor: String      // #RRGGBB
    let keyFillColor: String
    let specialKeyFillColor: String
    let textColor: String
    let cornerRadius: Double         // 0...14
    let borderWidth: Double
    let shadow: Bool
    let pattern: Pattern             // none / dots / grid / waves
    let font: FontWeight             // regular / bold
}
```

`AzooKeyTheme` への変換:

```swift
func makeTheme(spec: KeyboardThemeSpec) -> AzooKeyTheme {
    AzooKeyTheme(
        backgroundColor: .color(Color(hex: spec.backgroundColor)),
        picture: .none, // 柄がある場合は .uiImage(patternImage)
        textColor: .color(Color(hex: spec.textColor)),
        textFont: spec.font == .bold ? .bold : .regular,
        resultTextColor: .color(Color(hex: spec.textColor)),
        resultBackgroundColor: .color(Color(hex: spec.backgroundColor)),
        borderColor: .color(Color(hex: spec.textColor).opacity(0.08)),
        borderWidth: spec.borderWidth,
        normalKeyFillColor: .color(Color(hex: spec.keyFillColor)),
        specialKeyFillColor: .color(Color(hex: spec.specialKeyFillColor)),
        pushedKeyFillColor: .color(Color(hex: spec.keyFillColor).opacity(0.7)),
        keyShadow: spec.shadow ? .init(color: .color(.black.opacity(0.12)), radius: 1, x: 0, y: 1) : nil
    )
}
```

### 7.3 適用と同期

1. アプリでテーマを選択。
2. 所有確認（無料デフォルト以外）。
3. `ThemeIndexManager.load()` → `saveTheme(theme:)` → 返った index を `select(at:)`。
   - 同じアイテムを再適用したときにテーマファイルが増え続けないよう、`pf_keyboard_theme_index_<item_id>` を App Group に保存し、2 回目以降は同じ `id` を設定して上書きする。
   - 削除・デフォルト復元時は `remove(index:)` で不要なファイルを消す（index 0 は削除不可）。
4. App Group の `UserDefaults` に `pf_keyboard_theme_id` と `pf_keyboard_theme_revision` を書く。
5. キーボードは `viewWillAppear` → `setupKeyboardView` で `ThemeIndexManager` から読み直す。既存実装が毎回読むため、特別な通知は不要。
6. デフォルトに戻す: `select(at: 0)`（native）に戻し、`pf_keyboard_theme_id = default`。
7. App Group が使えない場合は native にフォールバックし、設定画面に警告を出す。

### 7.4 プレビュー

- アプリ内に `KeyboardThemePreview` を実装。実際の azooKey キーボードは呼ばず、同じ色・角丸・文字色でモックを描く。
- プレビューは購入前・購入後・一覧のすべてで使う。
- ダークモードは v0.4 ではテーマを 1 つだけ適用（`select(at:)` は light/dark 両方に同じ index を入れる）。将来は light/dark 別テーマへ拡張。

---

## 8. PositiveJudgeSwift 統合

### 8.1 現状の問題

- executable ターゲットで、トップレベルに `exit()` や `CommandLine.arguments` がある。アプリから import できない。
- macOS 13 のみ。iOS 17 のライブラリターゲットが必要。
- `URLSession` で東北大学辞書を取得する。プライバシー説明とライセンスの追加確認が必要。
- `Process` / `unzip` / `tar` を使って辞書を展開する。iOS では使えない。
- `NaturalLanguage` は iOS でも利用可能。拡張でも追加 entitlement は不要。
- 判定理由は `reasons` にあるが、CLI 出力前提で API 化されていない。
- NOTICE が空で、元 Python 版のライセンスが不明。

### 8.2 リファクタ方針

`PositiveFinger/Judge/` にライブラリ相当のソースを置き、アプリ本体・キーボード拡張・`PositiveFingerCore` テストの 3 箇所から使う。

- `PositiveJudgeEngine.swift`
  - `struct PositiveJudgeResult { label, score, isPositive, isSarcasm, reasons, hits }`
  - `func judge(_ text: String, options: Options = .default) -> PositiveJudgeResult`
  - グローバル変数を `Options` と `Lexicon` に閉じ込める。
- `PositiveJudgeLexicon.swift`
  - 組み込みのポジ・ネガ語彙、否定語、逆接語、動詞活用、出来事コーパス。
  - 外部辞書の取得・展開コードは含めない。
- `PositiveJudgeTokenizer.swift`
  - `NLTagger` と `builtinTokens` のフォールバック。
- `PositiveJudgeAdapter.swift`
  - 既存 `PositiveExpressionAnalyzing` に適合させる。
  - `legacy` / `v2` / `compare` を切り替える。

既存 `PositiveEngine` は削除しない。`PositiveKeyboardTracker` はアダプタ経由で呼ぶ。

### 8.3 比較と切替

App Group の `pf_judge_mode`:

- `legacy`: 既存エンジンのみ。ポイント付与も legacy。
- `compare`: 両方実行。ポイント付与は legacy。`judgeSamples` と `judgeDisagreements` を端末内に加算（本文は保存しない）。reasons のカテゴリ別件数だけを持つ。
- `v2`: 新エンジンで判定。`label == "ポジティブ"` かつ `isSarcasm == false` かつポジ語ヒット 1 以上を付与条件にする。

切替手順:

1. 固定コーパスで `positive-judge-evaluate` を macOS 上で実行し、legacy と v2 の Precision / Recall / F1 を比較。
2. TestFlight では `compare` を既定にし、誤判定件数と理由カテゴリを収集（本文なし）。
3. 誤検出率が許容範囲になったら `v2` を既定にし、`legacy` はフォールバックとして残す。
4. 問題発生時は App Group の設定 1 つで `legacy` に戻せるようにする。

### 8.4 性能と入力体験

- 確定テキストが 200 文字以下なら同期実行。超える場合は legacy にフォールバック。
- `NLTagger` は呼び出しごとに生成し、共有インスタンスにしない（スレッド安全）。
- 目標: 1 判定 p95 20ms 以下。超える場合はキーボードの確定処理をブロックしないよう、判定を非同期化し、フィードバックと記録を後追いにする。
- 判定中も入力・変換・削除は止めない。

### 8.5 プライバシーとライセンス

- 外部辞書取得は無効化。同梱語彙 + 必要ならアプリに同梱した TSV のみ。
- `NaturalLanguage` は端末内処理。通信しない。
- 元 Python 版のライセンスと出典を `NOTICE.txt` / `Acknowledgements.txt` に記載する。確認できるまで TestFlight 配布しない。
- 東北大学辞書を同梱する場合は、辞書ライセンスと再配布条件を別途確認する。v0.4 では同梱しない。

---

## 9. 既存機能への影響

| 機能 | 影響 | 対応 |
|---|---|---|
| ポイント付与 5pt / 日 100pt | 変更なし | `pf_action('expression')` を維持 |
| ガチャ 25pt | 維持 | カタログに 6 キャラを登録。`pf_action('gacha')` 継続 |
| 交換所 sky / wordfriend | ショップへ移行 | 既存 ID をカタログに移行。`exchange` RPC は互換維持 |
| ランキング | 購入履歴と混ざらない | `reason='expression'` / `kind='expression'` のみ集計 |
| クエスト | 変更なし | 既存 `pf_action` を維持 |
| プロフィール | 背景・称号の選択肢が増える | `pf_equip` を追加。旧 `pf_update_profile` は互換 |
| 端末内 Snapshot | フィールド追加 | デコード時に旧フィールドから移行 |
| キーボード | 同意確認とテーマ読み直し | 入力処理は変更しない |
| デザイン | ポップな配色・指キャラを維持 | 新 UI も `Pop` 配色とベクター描画を踏襲 |
| デバッグメニュー | 新フィールドもリセット | `debugResetProgress` を更新 |

---

## 10. 実装フェーズ

### Phase 0: 前提確認（実装前）

- Xcode 26 / iOS 17 で現行コードがビルドできることを確認。
- PositiveJudgeSwift の元ライセンスを確認。
- プライバシーポリシーの公開 URL を決める。
- Supabase マイグレーションの適用方法（CLI / Dashboard）を決める。

### Phase 1: 同意

- `PrivacyConsent.swift` 追加。
- `PrivacyConsentView` 追加。
- 起動フローに全画面ゲートを追加。
- `PositiveKeyboardTracker` に同意ガードを追加。
- ポリシー全文画面と設定内の再表示導線。
- `debug()` の危険なゲート名を修正。

### Phase 2: データ基盤

- Supabase マイグレーション（カタログ、プロフィール列、ledger 列、RPC）。
- カタログのシード。
- `PFCloudState` / `PositiveCloud` にカタログ・実績・装備・履歴を追加。
- `Snapshot` 拡張と移行。
- SQL テスト（二重購入、残高不足、所有済み、装備不正）。

### Phase 3: ショップ UI

- ショップ 5 セクション。
- 購入確認シート。
- 称号・キャラクター・着せ替えの一覧と適用。
- 所持アイテム・履歴。
- ガチャ・交換所の導線統合。
- 既存 `exchangeItem` をカタログ駆動へ置き換え。

### Phase 4: キーボードテーマ

- `KeyboardThemeSpec` とカタログ定義。
- `KeyboardThemePreview`。
- `ThemeIndexManager` への保存・選択。
- `KeyBackground` の角丸 Environment 化。
- 柄画像の生成。
- キーボード側のテーマ読み直し確認。
- デフォルト復元。

### Phase 5: PositiveJudge 統合

- `PositiveFinger/Judge/` へリファクタ。
- CLI 依存・ネットワーク依存を除去。
- アダプタと `pf_judge_mode`。
- `compare` の差分カウンタ。
- 既存テスト + 新エンジンの判定ケース。
- 評価コーパスでの比較レポート。

### Phase 6: 検証・TestFlight

- プライバシー監査（points.json、通信、Console、クラッシュログ）。
- 実機でキーボードテーマの反映・復元を確認。
- 購入の二重タップ・通信断・復帰を確認。
- TestFlight 配布。

---

## 11. テスト計画

### 11.1 端末内ユニットテスト

- 同意 version の保存・移行・再同意。
- Snapshot の旧データ移行（`equipped` → `equippedCharacter` など）。
- 購入状態のローカル遷移（所有済み・残高不足・二重実行）。
- `PositiveJudgeAdapter` の legacy 互換。
- v2 の否定・逆接・皮肉・理由取得。
- 長文フォールバック。
- テーマ spec → 色・角丸の変換。

### 11.2 Supabase SQL テスト

- 同じ `request_id` で 2 回 `pf_purchase` → 残高減算 1 回、ledger 1 行。
- 残高不足 → 例外、残高・所有・ledger 不変。
- 所有済み → 課金なし。
- 異なる item で同じ `request_id` → 例外。
- 未所有の `pf_equip` → 例外。
- 実績 claim の二重実行 → 1 回だけ。
- ランキングが購入・ガチャ・実績の影響を受けない。
- RLS: 一般ユーザーが `pf_inventory` / `pf_wallets` を直接更新できない。

### 11.3 手動・UI テスト

- 初回起動で同意画面、同意後のみログインへ。
- ポリシー更新で再同意。
- 同意前にキーボードで検出・ポイントが増えない。
- ショップのカテゴリ表示、購入確認、キャンセル、残高不足。
- 購入直後の残高・所有・履歴の一致。
- 称号・キャラ・背景の適用とデフォルト復元。
- キーボードテーマのプレビュー、購入、適用、復元、キーボード再表示後の反映。
- フルアクセス OFF / App Group 不調時のフォールバック。
- ダークモードで文字が読める。

### 11.4 プライバシー確認

- `points.json` に本文・検出語が含まれない。
- 通信ログに本文が含まれない（UUID・アイテム ID・プロフィールのみ）。
- キーボードの Console に本文が出ない。
- クラッシュログ・アナリティクスに本文が含まれない。
- `PositiveJudgeSwift` が外部辞書を取得していない。

---

## 12. リスクと未決事項

### リスク

- **PositiveJudgeSwift のライセンス不明**: 配布前に必ず確認。確認できない場合は v0.4 で統合を見送る。
- **判定精度**: 皮肉・出来事照合は誤検出があり得る。ポイント付与は保守的にし、比較期間を設ける。
- **角丸・数字キー色**: azooKey のキー種別によっては追加パッチが必要。実機確認が必須。
- **テーマ保存の失敗**: App Group 不調時に native へ戻す。設定画面で警告。
- **サーバーカタログと同梱カタログの不一致**: 購入はサーバー検証、表示はサーバー優先。オフライン時のみ同梱。
- **Xcode 26 環境**: 現環境ではビルド不可。Phase 0 で確認。

### 決定済み

1. 「着せ替え」はルーム＋キーボード。キーボードは同カテゴリのサブタブ。
2. 外部辞書はアプリに同梱（ライセンス確認が前提）。
3. 同意バージョンは 1 から開始し、既存 `pf_privacy_consent_v1` を version 1 として移行する。

### 残りの未決事項

1. カタログ価格と実績条件（上記は提案値）。
2. PositiveJudgeSwift の元ライセンス・出典。
3. 判定の既定モード（TestFlight は `compare`、ポイントは `legacy` を推奨）。
4. プライバシーポリシーの公開 URL。
5. 東北大学評価極性辞書の同梱ライセンス。
6. アカウント削除の導線（App Store 審査上、アカウント作成がある場合は必要）。

---

## 13. ベータ配信前の不具合対応（2026-12-11）

### 修正したもの

- キーボード上下の余白: フィードバック表示を 26pt のレイアウト領域からオーバーレイへ変更し、`ignoresSafeArea()` を追加。キーボード高さの計算と表示が一致するようにした。
- 前向き表現の通知切れ: 1行 + `minimumScaleFactor(0.7)` のカプセル表示に変更。保存失敗時は別色で表示。
- キーボードが時々表示されない問題: 再利用する `KeyboardHostingController` を別の親から確実に detach してから再追加するよう修正。
- ショップのキーボードテーマ: プレビューを `GeometryReader` ベースに変更し、カード・所持一覧・購入確認のどの高さでも崩れないようにした。
- 購入確認画面: テーマのプレビュー、キャラ、ルームを表示し、`ScrollView` と `.medium/.large` に対応。
- ショップの分かりにくさ: カテゴリ説明、カテゴリバッジ、実績の「受け取る」表示を追加。
- 初期ログイン: メールの例をプレースホルダーから補助テキストへ移動。
- 同意画面: アプリアイコン（`BrandMark`）とアプリ名を追加。
- ポリシー URL: ChatGPT ホスティングから GitHub Pages 用の `docs/privacy.html` へ変更（`https://runrun128.github.io/PositiveFinger/privacy.html`）。
- 判定エンジン: 設定画面に「端末内・形態素解析（NLTagger）」と比較カウンタを表示。
- キャラクター: そら・はな・ゆず・もちを追加。ガチャは全10種。
- キャラクター成長: 検出回数から Lv. とゲージを表示（サーバー変更なし）。
- ルーム: ショップのルームカードと購入確認に、現在の相棒つきプレビューを追加。
- 入力方式: 設定で日本語・英語キーボードを「フリック」と「ローマ字（QWERTY・タップ）」から選べるようにした。初回はタップ入力しやすいQWERTYを既定にし、タイプ音と振動も初回オンにした（振動はフルアクセスが必要）。
- ガチャ: 確率表記を「全10種・各10%」に明確化。

### まだ必要な作業

- Xcode 26 環境で実機ビルドし、キーボードの余白・角丸・数字キー・テーマ反映を確認する。
- GitHub Pages を `main` ブランチの `/docs` から公開する（リポジトリ設定 → Pages）。
- Supabase に `202612100001` と `202612110001` を適用する。
- ポイント交換（商品券・PayPay など）は提携先が必要なため、ベータでは「アプリ内専用」のまま。
- ルームの飾りアイテム、キャラクターの表情・リアクションは次フェーズ。

---

## 14. コンテスト向け仕上げ（2026-12-12）

### 実装したもの

- 相棒ガチャの抽選対象を10種に統一。`PositiveActivityStore.characters` と `202612110001_more_characters.sql` の両方で、そら・はな・ゆず・もちが出るようにした。NEW バッジも追加。
- ホーム上部の挨拶をカード化し、褒めメッセージを添えた。チェックインとミッションをカード・進捗バー・報酬ボタンで整理し、ランキングとフレンドルームへの導線を追加。
- キーボードのダークモード問題を修正。`overrideUserInterfaceStyle = .light` をホストと SwiftUI の両方に適用し、`getCurrentTheme()` は常に選択中のカタログテーマを返すようにした。`resetToDefault()` もネイティブテーマではなくカタログの既定テーマを再インストールする。
- 予測候補の小ネタ。「ぽじてぃぶふぃんがー」「PositiveFinger」などの入力で「ポジティブフィンガー！！！」を候補の先頭に表示する。
- ポジティブことば図鑑。ずかんタブに「相棒 / ことば」の切替を追加し、20語をカテゴリ別に閲覧できるようにした。今日の一語も表示。
- ポイント獲得時の褒めメッセージ。`PositivePraise` に12種類のメッセージを用意し、キーボードの検出オーバーレイとホームの挨拶で表示する。
- フレンドルーム（試作）。ランキング上位から今日のMVPを表示し、3位までのメッセージと送信者を表示する。自分のメッセージはオプトイン時のみ、端末内に保存して表示する。
- 発表用の整理として `docs/CONTEST_SUMMARY.md` を追加。完成実装・実装準備・仮実装を分けて説明できるようにした。
- フレンドルームの本実装に向けたテーブル・RPC・プライバシー設計を `docs/FRIEND_ROOM_DESIGN.md` に整理した。

### 検証

- `swift test`: 25件成功。
- `swiftc -parse`: キーボード拡張の変更ファイルを含めて成功。
- iOS 17.4 SDK の `swiftc -typecheck`: アプリ側（azooKey スタブ使用）で成功。警告は既存の `onChange(of:perform:)` のみ。

### 残作業

- Supabase に `202612100001` と `202612110001` を適用し、サーバー抽選に新キャラが含まれることを確認する。
- Xcode 26 環境でキーボード拡張を実機ビルドし、ダークモード・テーマ・余白を確認する。
- フレンドルームのメッセージをサーバー保存する場合は、投稿・モデレーション・公開範囲の API と同意設計を追加する。
- AI メッセージを本実装する場合は、生成 API・利用規約・入力文を送らない方針との整合を決める。

