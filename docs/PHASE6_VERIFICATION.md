# v0.4 Phase 6 検証記録

> この文書は Phase 6 実装時の検証記録です。当時の項目と結果を保存しています。現在の機能は[現行仕様](SPEC.md)、配布ビルドの確認項目は[実機・配布ガイド](DEVICE_RUN.md)を参照してください。

最終更新: 2026-12-10

## 確認できたこと

| 項目 | 結果 | 根拠 |
| --- | --- | --- |
| 端末内のポイント・同意・判定・削除ロジック | 合格 | `swift test` 23件がすべて成功 |
| 新規Swiftファイルの構文 | 合格 | `swiftc -parse` 成功 |
| 入力本文のクラウド送信をしない設計 | 確認済み | キーボードは同意後にのみ判定し、クラウドへは操作UUIDとアクションのみ送信 |
| iPhone向け全体ビルド | 保留 | 現在のXcode 15.3はazooKey v3.1.1が要求するSwift 6.1/6.2を扱えない |
| Supabase移行SQL | 未適用 | ローカルにSupabase CLI/psqlがないため、本番反映前の実DBテストが必要 |

## 本番反映前のチェックリスト

- [ ] Xcode 26以降でアプリ本体・キーボード拡張をビルドする。
- [ ] iOS 17以降の実機で、テーマ適用・復元・数字キー・角丸・柄を確認する。
- [ ] `202612100001_shop_foundation.sql` をSupabase SQL Editorで実行する。
- [ ] SQL Editorで、購入の二重送信・残高不足・未所有アイテムの装備拒否・実績の二重獲得拒否を確認する。
- [ ] テストアカウントで`pf_bootstrap()`と`pf_history()`を確認する。
- [x] プライバシーポリシーURLを`PFPrivacyPolicyURL`に設定し、サイトの`privacy.html`を追加した。サイト公開後に実URLで開けることを確認する。
- [x] アカウント削除を、利用者がアプリから開始できる形で実装した。`delete-account` Edge Functionのデプロイと実アカウントでの確認が必要。サービスロールキーはアプリに含めない。
- [x] 現在の判定エンジンは、第三者のPositiveJudgeSwiftコードや辞書ファイルを含めない形に整理した。
- 現在の辞書同梱状況と配布前のライセンス確認事項は、[第三者ライセンスと出典](../THIRD_PARTY_NOTICES.md)に記載しています。

## SQL Editorでの最低限の手動確認

ログイン済みユーザーで次を試す。`<item_id>`とUUIDは実際の値に置き換える。

```sql
select public.pf_bootstrap();
select public.pf_history();

-- 所持ポイントが十分にあるテストアカウントで一度だけ成功し、同じUUIDなら二重消費しないこと
select public.pf_purchase('theme_soda', '00000000-0000-0000-0000-000000000001'::uuid);
select public.pf_purchase('theme_soda', '00000000-0000-0000-0000-000000000001'::uuid);

-- 未所持アイテムは拒否されること
select public.pf_equip('keyboard_theme', 'night');
```

ポイントを付与して検証する場合は、既存の運営用`pf_admin_grant`だけを利用し、テスト終了後にテストアカウントの残高・履歴を確認する。
