# フレンドルーム / MVP / ランキング設計メモ

最終更新: 2026-12-12
状態: **仮実装 + 設計案**（サーバー保存は未実装）

## いま動いている範囲（試作）

- 既存の `pf_leaderboard` の上位から「今日のMVP」を表示する。
- 3位までのユーザー名・ポイント・メッセージを表示する。
- ほかの人のメッセージは `PositivePraise.roomMessage` による自動文。
- 自分のメッセージは設定でオプトインしたときだけ、`AppStorage`（端末内）に保存して表示する。
- メッセージ本文はサーバーへ送信していない。

この範囲はサーバー変更なしでデモできる。

## 本実装の設計案

### 方針

1. ランキング・ルームへの掲載は本人のオプトインを必須にする。
2. ルームのメッセージは40文字まで。NG ワードと通報導線を用意する。
3. 入力した文章そのものは保存しない。メッセージ欄だけが任意投稿。
4. MVP は「今日の獲得ポイント」で決め、同点は同順位。
5. AI メッセージは、名前とポイントだけを渡して生成する（入力文は渡さない）。

### テーブル案

```sql
-- ルーム
create table if not exists public.pf_rooms (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 1 and 24),
  owner_id uuid not null references auth.users(id) on delete cascade,
  invite_code text not null unique,
  created_at timestamptz not null default now()
);

-- メンバー（参加は明示操作）
create table if not exists public.pf_room_members (
  room_id uuid not null references public.pf_rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now(),
  primary key (room_id, user_id)
);

-- 任意のひとこと（オプトイン時のみ）
create table if not exists public.pf_room_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.pf_rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 40),
  day_jst date not null default ((now() at time zone 'Asia/Tokyo')::date),
  hidden boolean not null default false,
  created_at timestamptz not null default now(),
  unique (room_id, user_id, day_jst)
);
```

RLS の要点:

- `pf_rooms`: メンバーだけが select。作成は本人。更新は owner のみ。
- `pf_room_members`: 自分が参加しているルームのメンバーだけ select。insert は本人。
- `pf_room_messages`: 同じルームのメンバーだけ select。insert は本人かつ `hidden = false`。update/delete は本人または owner。

### RPC 案

```sql
-- ルームの今日のランキング + MVP + 3位までのメッセージ
create or replace function public.pf_room_board(p_room uuid)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  with member as (
    select 1 from public.pf_room_members
    where room_id = p_room and user_id = public.pf_require_user()
  ),
  score as (
    select w.user_id, p.display_name,
           coalesce(sum(l.amount) filter (where l.reason = 'expression'), 0)::int as points
    from public.pf_wallets w
    join public.pf_profiles p on p.id = w.user_id
    join public.pf_room_members m on m.user_id = w.user_id and m.room_id = p_room
    left join public.pf_ledger l
      on l.user_id = w.user_id
     and (l.created_at at time zone 'Asia/Tokyo')::date = (now() at time zone 'Asia/Tokyo')::date
    where exists (select 1 from member)
      and p.leaderboard_opt_in
    group by w.user_id, p.display_name
  )
  select jsonb_build_object(
    'entries', coalesce(jsonb_agg(to_jsonb(score) order by points desc), '[]'::jsonb)
  ) from score;
$$;
```

メッセージは `pf_room_board` とは別に、`pf_room_messages` を RLS 付きで select する。
 MVP の自動文はクライアントで組み立てるか、`pf_room_mvp_message(p_room)` で返す。

### AI メッセージ

- ベータ: 現在の `PositivePraise.mvpMessage(name:points:)` のような固定文。
- 本実装: サーバー側で「表示名・ポイント・順位」だけをプロンプトに渡す。
- 入力した文章、検出した表現、キーボードの内容は渡さない。
- 生成に失敗したら固定文へフォールバックする。
- 生成結果は短く（80文字以内）、個人を評価しない文体にする。

## 実装順序

1. ルーム作成・招待コード参加の API。
2. 今日のポイント集計と MVP 表示。
3. 40文字メッセージの投稿（オプトイン）。
4. 通報・非表示・モデレーション。
5. AI メッセージ（任意。固定文で十分デモ可能）。

## プライバシー上の注意

- ルームのメッセージは「入力した文章」ではなく、ユーザーが任意で書いた公開用のひとこと。
- オプトインを外したら、そのユーザーのメッセージは他者に表示しない。
- 退会時は `on delete cascade` でルーム・メッセージを削除する。
- 運営がキーボード入力を閲覧する経路は作らない。
