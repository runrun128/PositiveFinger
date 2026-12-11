-- PositiveFinger v0.4 shop foundation.
-- Server-authoritative catalog, atomic purchases, equipment, achievements, and history.
begin;

-- 1. Profile slots. Legacy background/title remain mirrored for older clients.
alter table public.pf_profiles
  add column if not exists equipped_character text not null default 'momo',
  add column if not exists favorite_character text not null default 'momo',
  add column if not exists equipped_outfit text not null default 'paper',
  add column if not exists equipped_title text not null default 'none',
  add column if not exists equipped_keyboard_theme text not null default 'default';

-- 2. Ledger metadata. Existing rows are classified below.
alter table public.pf_ledger
  add column if not exists kind text not null default 'legacy',
  add column if not exists item_id text;

create index if not exists pf_ledger_user_kind on public.pf_ledger(user_id, kind, created_at desc);

-- 3. Catalog.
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

alter table public.pf_catalog enable row level security;
drop policy if exists catalog_read on public.pf_catalog;
create policy catalog_read on public.pf_catalog for select to authenticated using (true);
drop policy if exists catalog_admin on public.pf_catalog;
create policy catalog_admin on public.pf_catalog for all to authenticated
  using (public.pf_is_admin()) with check (public.pf_is_admin());
revoke all on public.pf_catalog from anon, authenticated;
grant select, insert, update, delete on public.pf_catalog to authenticated;

-- 4. Fill kind/item_id for new and existing ledger rows.
create or replace function public.pf_ledger_fill() returns trigger
language plpgsql set search_path='' as $$
begin
  if new.kind is null or new.kind = 'legacy' then
    new.kind := case
      when new.reason = 'expression' then 'expression'
      when new.reason = 'checkin' then 'checkin'
      when new.reason in ('sky','wordfriend') then 'exchange'
      when new.reason in ('momo','soda','lemon','mint','lilac','peach','sora','hana','yuzu','mochi') then 'gacha'
      when new.reason in ('first_word','five_words') then 'mission'
      when new.reason = 'purchase' then 'purchase'
      when new.reason = 'achievement' then 'achievement'
      when new.reason = 'admin_test' then 'admin_test'
      else 'other'
    end;
  end if;
  if new.item_id is null then
    new.item_id := case
      when new.reason in ('sky','wordfriend','momo','soda','lemon','mint','lilac','peach','sora','hana','yuzu','mochi','first_word','five_words') then new.reason
      else null
    end;
  end if;
  return new;
end $$;

drop trigger if exists pf_ledger_fill on public.pf_ledger;
create trigger pf_ledger_fill before insert on public.pf_ledger
for each row execute function public.pf_ledger_fill();

update public.pf_ledger
set kind = case
      when reason = 'expression' then 'expression'
      when reason = 'checkin' then 'checkin'
      when reason in ('sky','wordfriend') then 'exchange'
      when reason in ('momo','soda','lemon','mint','lilac','peach','sora','hana','yuzu','mochi') then 'gacha'
      when reason in ('first_word','five_words') then 'mission'
      when reason = 'admin_test' then 'admin_test'
      else 'other'
    end,
    item_id = case
      when reason in ('sky','wordfriend','momo','soda','lemon','mint','lilac','peach','sora','hana','yuzu','mochi','first_word','five_words') then reason
      else item_id
    end
where kind = 'legacy';

-- 5. Achievement evaluation. Only known rule types are accepted.
create or replace function public.pf_achievement_met(p_rule jsonb, p_user uuid) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare t text := p_rule->>'type';
        g integer := coalesce((p_rule->>'gte')::integer, 0);
begin
  if t = 'expression_count' then
    return (select count(*) from public.pf_ledger where user_id = p_user and kind = 'expression') >= g;
  elsif t = 'streak' then
    return coalesce((select streak from public.pf_wallets where user_id = p_user), 0) >= g;
  elsif t = 'checkin_count' then
    return (select count(*) from public.pf_ledger where user_id = p_user and kind = 'checkin') >= g;
  else
    return false;
  end if;
end $$;

-- 6. Atomic purchase. The request id deduplicates retries.
create or replace function public.pf_purchase(p_item text, p_request uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
        w public.pf_wallets;
        c public.pf_catalog;
        prior public.pf_ledger;
        owned boolean;
begin
  if p_item is null or p_request is null then
    raise exception '購入内容を確認してください';
  end if;
  select * into w from public.pf_wallets where user_id = u for update;
  select * into prior from public.pf_ledger where user_id = u and request_id = p_request;
  if found then
    if prior.kind <> 'purchase' or prior.item_id is distinct from p_item then
      raise exception '前の操作と内容が違います';
    end if;
    return jsonb_build_object('balance', w.balance, 'item', p_item, 'duplicate', true, 'owned', true);
  end if;
  select * into c from public.pf_catalog where item_id = p_item and active;
  if not found then
    raise exception 'アイテムが見つかりません';
  end if;
  if c.cost <= 0 then
    raise exception 'このアイテムは購入できません';
  end if;
  select exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) into owned;
  if owned then
    return jsonb_build_object('balance', w.balance, 'item', p_item, 'duplicate', false, 'owned', true);
  end if;
  if w.balance < c.cost then
    raise exception 'ポイントが足りません';
  end if;
  update public.pf_wallets set balance = w.balance - c.cost where user_id = u;
  insert into public.pf_inventory(user_id, item_id, quantity) values (u, p_item, 1);
  insert into public.pf_ledger(user_id, request_id, reason, amount, kind, item_id)
    values (u, p_request, 'purchase', -c.cost, 'purchase', p_item);
  return jsonb_build_object('balance', w.balance - c.cost, 'item', p_item, 'duplicate', false, 'owned', true);
end $$;

-- 7. Equipment. Default ids are free; everything else must be owned.
create or replace function public.pf_equip(p_slot text, p_item text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
  if p_slot is null or p_item is null then
    raise exception '設定を確認してください';
  end if;
  if p_slot = 'character' then
    if p_item <> 'momo' and not exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) then
      raise exception 'この相棒はまだ持っていません';
    end if;
    update public.pf_profiles set equipped_character = p_item where id = u;
  elsif p_slot = 'favorite' then
    if p_item <> 'momo' and not exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) then
      raise exception 'この相棒はまだ持っていません';
    end if;
    update public.pf_profiles set favorite_character = p_item where id = u;
  elsif p_slot = 'outfit' then
    if p_item <> 'paper' and not exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) then
      raise exception 'この着せ替えはまだ持っていません';
    end if;
    update public.pf_profiles set equipped_outfit = p_item, background = p_item where id = u;
  elsif p_slot = 'title' then
    if p_item <> 'none' and not exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) then
      raise exception 'この称号はまだ持っていません';
    end if;
    update public.pf_profiles set equipped_title = p_item, title = p_item where id = u;
  elsif p_slot = 'keyboard_theme' then
    if p_item <> 'default' and not exists(select 1 from public.pf_inventory where user_id = u and item_id = p_item) then
      raise exception 'このテーマはまだ持っていません';
    end if;
    update public.pf_profiles set equipped_keyboard_theme = p_item where id = u;
  else
    raise exception '設定が見つかりません';
  end if;
  return (select to_jsonb(p) from public.pf_profiles p where id = u);
end $$;

-- 8. Achievement claim. Idempotent by request id and by ownership.
create or replace function public.pf_claim_achievement(p_id text, p_request uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
        c public.pf_catalog;
        prior public.pf_ledger;
begin
  if p_id is null or p_request is null then
    raise exception '実績を確認してください';
  end if;
  select * into prior from public.pf_ledger where user_id = u and request_id = p_request;
  if found then
    if prior.kind <> 'achievement' or prior.item_id is distinct from p_id then
      raise exception '前の操作と内容が違います';
    end if;
    return jsonb_build_object('item', p_id, 'duplicate', true, 'owned', true);
  end if;
  select * into c from public.pf_catalog where item_id = p_id and active and achievement_rule is not null;
  if not found then
    raise exception '実績が見つかりません';
  end if;
  if exists(select 1 from public.pf_inventory where user_id = u and item_id = p_id) then
    return jsonb_build_object('item', p_id, 'duplicate', true, 'owned', true);
  end if;
  if not public.pf_achievement_met(c.achievement_rule, u) then
    raise exception 'まだ達成していません';
  end if;
  insert into public.pf_inventory(user_id, item_id, quantity) values (u, p_id, 1) on conflict do nothing;
  insert into public.pf_ledger(user_id, request_id, reason, amount, kind, item_id)
    values (u, p_request, 'achievement', 0, 'achievement', p_id);
  return jsonb_build_object('item', p_id, 'duplicate', false, 'owned', true);
end $$;

-- 9. Recent history for the app.
create or replace function public.pf_history() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
  return coalesce((
    select jsonb_agg(x order by x.created_at desc)
    from (
      select l.created_at, l.kind, l.item_id, l.amount,
             coalesce(c.name, l.item_id, l.reason) as name
      from public.pf_ledger l
      left join public.pf_catalog c on c.item_id = l.item_id
      where l.user_id = u
      order by l.created_at desc
      limit 50
    ) x
  ), '[]'::jsonb);
end $$;

-- 10. Profile updates stay compatible with the old UI but validate against the catalog
--     and mirror the legacy background/title columns into the new slots.
create or replace function public.pf_update_profile(p_name text,p_ranking boolean,p_background text,p_title text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=public.pf_require_user(); n text:=btrim(p_name); begin
 if n is null or char_length(n) not between 2 and 16 or n~'[[:cntrl:]]' then raise exception 'ニックネームは2〜16文字で入力してください'; end if;
 if p_ranking is null or p_background is null or p_title is null then raise exception '設定を確認してください'; end if;
 if not exists(select 1 from public.pf_catalog where item_id=p_background and category='outfit' and active)
    or (p_title<>'none' and not exists(select 1 from public.pf_catalog where item_id=p_title and category='title' and active)) then
   raise exception '設定が見つかりません';
 end if;
 if p_background<>'paper' and not exists(select 1 from public.pf_inventory where user_id=u and item_id=p_background) then
   raise exception 'この着せ替えはまだ持っていません';
 end if;
 if p_title<>'none' and not exists(select 1 from public.pf_inventory where user_id=u and item_id=p_title) then
   raise exception 'この称号はまだ持っていません';
 end if;
 update public.pf_profiles set display_name=n,nickname_set=true,leaderboard_opt_in=p_ranking,
   background=p_background,title=p_title,equipped_outfit=p_background,equipped_title=p_title where id=u;
 return (select to_jsonb(p) from public.pf_profiles p where id=u);
end $$;

-- 11. Bootstrap includes the catalog and achievement state.
create or replace function public.pf_bootstrap() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
  return jsonb_build_object(
    'profile', (select to_jsonb(p) from public.pf_profiles p where id = u),
    'wallet', (select to_jsonb(w) from public.pf_wallets w where user_id = u),
    'inventory', coalesce((select jsonb_agg(i) from public.pf_inventory i where user_id = u), '[]'::jsonb),
    'announcements', coalesce((select jsonb_agg(a order by a.updated_at desc) from public.pf_announcements a where a.published), '[]'::jsonb),
    'events', coalesce((select jsonb_agg(e order by e.starts_at) from public.pf_events e where e.published), '[]'::jsonb),
    'memberships', coalesce((select jsonb_agg(m) from public.pf_event_members m where m.user_id = u), '[]'::jsonb),
    'missions', coalesce((select jsonb_agg(c.mission) from public.pf_mission_claims c where c.user_id = u and c.day = (now() at time zone 'Asia/Tokyo')::date), '[]'::jsonb),
    'catalog', coalesce((
      select jsonb_agg(jsonb_build_object(
        'item_id', c.item_id, 'category', c.category, 'name', c.name,
        'description', c.description, 'cost', c.cost, 'rarity', c.rarity,
        'asset', c.asset, 'sort', c.sort
      ) order by c.sort, c.item_id)
      from public.pf_catalog c where c.active
    ), '[]'::jsonb),
    'achievements', coalesce((
      select jsonb_agg(jsonb_build_object(
        'item_id', c.item_id, 'name', c.name, 'description', c.description,
        'rarity', c.rarity, 'asset', c.asset,
        'owned', exists(select 1 from public.pf_inventory i where i.user_id = u and i.item_id = c.item_id),
        'unlocked', public.pf_achievement_met(c.achievement_rule, u)
      ) order by c.sort, c.item_id)
      from public.pf_catalog c where c.active and c.achievement_rule is not null
    ), '[]'::jsonb)
  );
end $$;

revoke all on function public.pf_achievement_met(jsonb, uuid), public.pf_ledger_fill()
  from public, anon;
revoke all on function public.pf_purchase(text, uuid), public.pf_equip(text, text),
  public.pf_claim_achievement(text, uuid), public.pf_history()
  from public, anon;
grant execute on function public.pf_purchase(text, uuid), public.pf_equip(text, text),
  public.pf_claim_achievement(text, uuid), public.pf_history()
  to authenticated;
grant execute on function public.pf_bootstrap() to authenticated;

-- 12. Initial catalog. Prices are proposals and can be changed server-side.
insert into public.pf_catalog (item_id, category, name, description, cost, rarity, asset, sort, active, achievement_rule) values
  ('wordfriend', 'title', 'ことばの友', 'ホームのバッジに、あなたの称号を。', 50, 'common', 'title.wordfriend', 10, true, null),
  ('title_first_word', 'title', 'はじめの一歩', 'はじめてことばを見つけた証。', 0, 'common', 'title.first_word', 20, true, '{"type":"expression_count","gte":1}'::jsonb),
  ('title_100_words', 'title', 'ことばの探求者', '100のことばを見つけた証。', 0, 'rare', 'title.100_words', 30, true, '{"type":"expression_count","gte":100}'::jsonb),
  ('title_7_days', 'title', '七日つづき', '7日つづけて開いた証。', 0, 'rare', 'title.7_days', 40, true, '{"type":"streak","gte":7}'::jsonb),
  ('title_1000_words', 'title', 'ことばの灯火', '1000のことばを見つけた証。', 0, 'epic', 'title.1000_words', 50, true, '{"type":"expression_count","gte":1000}'::jsonb),
  ('title_star', 'title', '星のまたたき', '夜空にひかる、特別な称号。', 200, 'epic', 'title.star', 60, true, null),
  ('momo', 'character', 'もも', 'のんびり、きみのペースで。', 0, 'common', 'character.momo', 110, true, null),
  ('soda', 'character', 'ソーダ', 'ちょっとひと息、しゅわっと。', 150, 'common', 'character.soda', 120, true, null),
  ('lemon', 'character', 'レモン', '小さなできたを、ひとつずつ。', 150, 'common', 'character.lemon', 130, true, null),
  ('mint', 'character', 'ミント', 'いつものことばに、深呼吸。', 200, 'rare', 'character.mint', 140, true, null),
  ('lilac', 'character', 'ライラック', '今日はどんなことばに会える？', 200, 'rare', 'character.lilac', 150, true, null),
  ('peach', 'character', 'ピーチ', 'ありがとうって、あったかい。', 300, 'epic', 'character.peach', 160, true, null),
  ('sora', 'character', 'そら', '雲よりも高く、気分は晴れ。', 180, 'rare', 'character.sora', 170, true, null),
  ('hana', 'character', 'はな', '小さな花を、毎日に。', 220, 'rare', 'character.hana', 180, true, null),
  ('yuzu', 'character', 'ゆず', 'すっぱくても、あったかい。', 260, 'epic', 'character.yuzu', 190, true, null),
  ('mochi', 'character', 'もち', 'ふわふわ、やさしい手ざわり。', 320, 'epic', 'character.mochi', 200, true, null),
  ('paper', 'outfit', 'いつものクリーム', 'あたたかい、いつもの部屋。', 0, 'common', 'outfit.paper', 210, true, null),
  ('sky', 'outfit', 'ソーダの空', 'ホームやずかんを、さわやかな空色に。', 100, 'common', 'outfit.sky', 220, true, null),
  ('sunset', 'outfit', '夕焼けの部屋', '一日の終わりに、あたたかな色。', 150, 'rare', 'outfit.sunset', 230, true, null),
  ('forest', 'outfit', '森のこもれび', '木もれ日のやさしい部屋。', 160, 'rare', 'outfit.forest', 240, true, null),
  ('default', 'keyboard_theme', 'いつものキーボード', '標準のキーボード配色。', 0, 'common', 'theme.default', 310, true, null),
  ('theme_soda', 'keyboard_theme', 'ソーダ', 'しゅわっと軽やかなキーボード。', 120, 'common', 'theme.soda', 320, true, null),  ('sakura', 'keyboard_theme', 'さくら', 'やわらかな春色のキーボード。', 200, 'rare', 'theme.sakura', 330, true, null),
  ('night', 'keyboard_theme', 'よるのしずく', '落ち着いた夜のキーボード。', 250, 'epic', 'theme.night', 340, true, null)
on conflict (item_id) do update set
  category = excluded.category,
  name = excluded.name,
  description = excluded.description,
  cost = excluded.cost,
  rarity = excluded.rarity,
  asset = excluded.asset,
  sort = excluded.sort,
  active = excluded.active,
  achievement_rule = excluded.achievement_rule;

commit;
