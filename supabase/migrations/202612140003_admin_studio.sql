-- PositiveFinger Studio. The private studio uses ordinary user JWTs.
begin;

alter table public.pf_profiles add column if not exists suspended_until timestamptz;


create table if not exists public.pf_admin_operations (
    id uuid primary key,
    actor uuid references auth.users(id) on delete set null,
    user_id uuid not null references public.pf_profiles(id) on delete cascade,
    action text not null,
    mode text not null check (mode in ('test', 'distribution', 'management')),
    item_id text,
    amount integer not null,
    remaining integer not null default 0 check (remaining >= 0),
    note text not null,
    created_at timestamptz not null default now(),
    revoked_at timestamptz
);
alter table public.pf_admin_operations enable row level security;
revoke all on public.pf_admin_operations from public, anon, authenticated;
create index if not exists pf_admin_operations_user on public.pf_admin_operations(user_id, created_at, id);

create or replace function public.pf_is_suspended(p_suspended boolean, p_until timestamptz)
returns boolean language sql stable set search_path='' as $$
    select p_suspended and (p_until is null or p_until > now())
$$;

create or replace function public.pf_require_user() returns uuid
language plpgsql security definer set search_path='' as $$
declare u uuid := auth.uid();
begin
    if u is null then raise exception 'ログインしてください' using errcode = '42501'; end if;
    insert into public.pf_profiles(id) values (u) on conflict do nothing;
    if exists (select 1 from public.pf_profiles where id=u and public.pf_is_suspended(suspended,suspended_until)) then
        raise exception 'このアカウントは利用停止中です' using errcode = '42501';
    end if;
    insert into public.pf_wallets(user_id) values (u) on conflict do nothing;
    return u;
end $$;

create or replace function public.pf_require_admin() returns uuid
language plpgsql security definer set search_path='' as $$
begin
    if auth.uid() is null or not public.pf_is_admin() then
        raise exception '運営権限が必要です' using errcode = '42501';
    end if;
    return public.pf_require_user();
end $$;

-- Keep the previous studio's direct profile update working for ordinary users.
create or replace function public.pf_admin_may_modify(p_user uuid) returns boolean
language sql stable security definer set search_path='' as $$
    select public.pf_is_admin() and p_user<>auth.uid()
       and not exists(select 1 from public.pf_admins where user_id=p_user)
$$;
revoke all on function public.pf_admin_may_modify(uuid) from public,anon;
grant execute on function public.pf_admin_may_modify(uuid) to authenticated;
drop policy if exists profiles_admin on public.pf_profiles;
create policy profiles_admin on public.pf_profiles for update to authenticated
using(public.pf_admin_may_modify(id)) with check(public.pf_admin_may_modify(id));

create or replace function public.pf_legacy_suspend_update() returns trigger
language plpgsql set search_path='' as $$
begin
    if current_user='authenticated' and new.suspended is distinct from old.suspended then
        new.suspended_until:=null;
    end if;
    return new;
end $$;
revoke all on function public.pf_legacy_suspend_update() from public,anon,authenticated;
drop trigger if exists pf_legacy_suspend_update on public.pf_profiles;
create trigger pf_legacy_suspend_update before update of suspended on public.pf_profiles
for each row execute function public.pf_legacy_suspend_update();

create or replace function public.pf_admin_search(p_query text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare q text := btrim(coalesce(p_query,''));
begin
    perform public.pf_require_admin();
    if char_length(q)>40 then raise exception '検索は40文字以内で入力してください'; end if;
    return coalesce((select jsonb_agg(x) from (
        select p.id,p.display_name,
               public.pf_is_suspended(p.suspended,p.suspended_until) as suspended,
               p.suspended_until,p.created_at,coalesce(w.balance,0) as balance,
               exists (select 1 from public.pf_admins a where a.user_id=p.id) as is_admin
        from public.pf_profiles p left join public.pf_wallets w on w.user_id=p.id
        where q='' or strpos(lower(p.display_name),lower(q))>0 or strpos(p.id::text,lower(q))>0
        order by p.created_at desc,p.id limit 50
    )x),'[]'::jsonb);
end $$;

create or replace function public.pf_admin_member(p_user uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
    perform public.pf_require_admin();
    select jsonb_build_object(
        'id',p.id,'display_name',p.display_name,
        'suspended',public.pf_is_suspended(p.suspended,p.suspended_until),
        'suspended_until',p.suspended_until,'balance',coalesce(w.balance,0),
        'is_admin',exists (select 1 from public.pf_admins a where a.user_id=p.id),
        'inventory',coalesce((
            select jsonb_agg(jsonb_build_object('item_id',i.item_id,'name',coalesce(c.name,i.item_id),
                'category',coalesce(c.category,case when odds.item_id is not null then 'character' else 'other' end),
                'quantity',i.quantity) order by i.item_id)
            from public.pf_inventory i
            left join public.pf_catalog c on c.item_id=i.item_id
            left join public.pf_capsule_odds() odds on odds.item_id=i.item_id
            where i.user_id=p.id
        ),'[]'::jsonb),
        'operations',coalesce((
            select jsonb_agg(to_jsonb(o) order by o.created_at desc, o.id)
            from (
                select op.id,op.action,op.mode,op.item_id,op.amount,op.remaining,op.note,op.created_at,op.revoked_at,
                       staff.display_name as operator
                from public.pf_admin_operations op
                left join public.pf_profiles staff on staff.id=op.actor
                where op.user_id=p.id
                order by (op.mode='test' and op.remaining>0 and op.revoked_at is null) desc,op.created_at desc,op.id
                limit 100
            ) o
        ),'[]'::jsonb)
    ) into result
    from public.pf_profiles p left join public.pf_wallets w on w.user_id=p.id where p.id=p_user;
    if result is null then raise exception 'アカウントが見つかりません'; end if;
    return result;
end $$;

-- Operations which change balances lock the same wallet row as all ordinary spends.
-- Spending debits test grants first, so a later reversal cannot reclaim earned points.
create or replace function public.pf_consume_test_grants(p_user uuid,p_action text,p_item text,p_amount integer)
returns void language plpgsql set search_path='' as $$
declare entry record; rest integer:=p_amount; consumed integer;
begin
    for entry in
        select id,remaining from public.pf_admin_operations
        where user_id=p_user and action=p_action and mode='test'
          and item_id is not distinct from p_item and remaining>0 and revoked_at is null
        order by created_at,id for update
    loop
        consumed:=least(rest,entry.remaining);
        update public.pf_admin_operations set remaining=remaining-consumed where id=entry.id;
        rest:=rest-consumed;
        exit when rest=0;
    end loop;
end $$;

create or replace function public.pf_track_test_spend() returns trigger
language plpgsql security definer set search_path='' as $$
begin
    if new.amount<0 and new.reason not in ('admin_test_revoke','admin_reset') then
        perform public.pf_consume_test_grants(new.user_id,'grant_points',null,-new.amount);
    end if;
    return new;
end $$;
drop trigger if exists pf_track_test_spend on public.pf_ledger;
create trigger pf_track_test_spend after insert on public.pf_ledger
for each row execute function public.pf_track_test_spend();

create or replace function public.pf_admin_remove_item(p_user uuid,p_item text,p_amount integer)
returns void language plpgsql set search_path='' as $$
declare owned integer;
begin
    select quantity into owned from public.pf_inventory where user_id=p_user and item_id=p_item for update;
    if coalesce(owned,0)<p_amount then raise exception '所持数が足りません'; end if;
    if owned=p_amount then
        delete from public.pf_inventory where user_id=p_user and item_id=p_item;
        update public.pf_profiles set
            equipped_character=case when equipped_character=p_item then 'momo' else equipped_character end,
            favorite_character=case when favorite_character=p_item then 'momo' else favorite_character end,
            equipped_title=case when equipped_title=p_item then 'none' else equipped_title end,
            title=case when title=p_item then 'none' else title end,
            equipped_outfit=case when equipped_outfit=p_item then 'paper' else equipped_outfit end,
            background=case when background=p_item then 'paper' else background end,
            equipped_keyboard_theme=case when equipped_keyboard_theme=p_item then 'default' else equipped_keyboard_theme end
        where id=p_user;
    else
        update public.pf_inventory set quantity=quantity-p_amount where user_id=p_user and item_id=p_item;
    end if;
end $$;

create or replace function public.pf_admin_manage(
    p_user uuid,p_action text,p_request uuid,p_note text,p_mode text default 'management',
    p_item text default null,p_amount integer default 0,p_source uuid default null,
    p_confirm text default null
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
    operator_id uuid:=public.pf_require_admin();
    member public.pf_profiles;
    wallet public.pf_wallets;
    previous public.pf_admin_operations;
    source public.pf_admin_operations;
    note text:=btrim(coalesce(p_note,''));
    credits integer:=0;
    ledger_reason text;
    after_until timestamptz;
begin
    if p_user is null or p_request is null or p_action is null or p_amount is null
        or p_mode is null or char_length(note) not between 1 and 120 then
        raise exception '対象と理由を確認してください';
    end if;
    if p_action in ('delete_account','reset_progress','suspend','unsuspend') then
        -- Lock the Auth row so concurrent FK-backed promotions cannot race the protected-account check.
        perform 1 from auth.users where id=p_user for update;
        if p_user=operator_id or exists(select 1 from public.pf_admins where user_id=p_user) then
            raise exception '管理者アカウントにはこの操作を実行できません' using errcode='42501';
        end if;
    end if;
    select * into member from public.pf_profiles where id=p_user for update;
    if not found then
        if p_action='delete_account' and p_confirm=p_user::text and not exists(select 1 from auth.users where id=p_user) then
            return jsonb_build_object('deleted',true);
        end if;
        raise exception 'アカウントが見つかりません';
    end if;
    select * into wallet from public.pf_wallets where user_id=p_user for update;
    if not found then raise exception '残高が見つかりません'; end if;
    select * into previous from public.pf_admin_operations where id=p_request;
    if found then
        if previous.user_id<>p_user or previous.actor is distinct from operator_id
            or previous.action<>p_action or previous.mode<>p_mode or previous.note<>note
            or previous.item_id is distinct from p_item or previous.amount<>p_amount
            or (p_action='revoke_test' and p_item is distinct from p_source::text) then
            raise exception '前回の操作と内容が違います';
        end if;
        return jsonb_build_object('duplicate',true);
    end if;
    if p_action in ('grant_points','grant_character') then
        if p_mode not in ('test','distribution') or public.pf_is_suspended(member.suspended,member.suspended_until) then
            raise exception '付与区分またはアカウントの状態を確認してください';
        end if;
        if p_action='grant_points' then
            if p_item is not null or p_amount not between 1 and 10000 or wallet.balance>1000000-p_amount then
                raise exception '付与は1〜10,000 pt、残高は100万 pt以下です';
            end if;
            credits:=p_amount;
        else
            if p_amount not between 1 and 100 or not exists(select 1 from public.pf_capsule_odds() where item_id=p_item) then
                raise exception '相棒と配布数を確認してください';
            end if;
            insert into public.pf_inventory(user_id,item_id,quantity) values(p_user,p_item,p_amount)
            on conflict(user_id,item_id) do update set quantity=public.pf_inventory.quantity+excluded.quantity;
        end if;
        ledger_reason:=case when p_mode='test' then 'admin_test' else 'admin_distribution' end;
    elsif p_mode<>'management' then
        raise exception '操作区分を確認してください';
    elsif p_action='revoke_test' then
        if p_source is null or p_item is distinct from p_source::text or p_amount<>0 then raise exception '取り消す付与を確認してください'; end if;
        select * into source from public.pf_admin_operations where id=p_source and user_id=p_user and mode='test' for update;
        if not found or source.revoked_at is not null then raise exception 'この付与は取り消せません'; end if;
        if source.remaining<=0 then raise exception '取り消せる分が残っていません'; end if;
        if source.action='grant_points' then
            if wallet.balance<source.remaining then raise exception '残高が変わりました。操作を確認してください'; end if;
            credits:=-source.remaining;
        elsif source.action='grant_character' then
            perform public.pf_admin_remove_item(p_user,source.item_id,source.remaining);
        else
            raise exception 'この付与は取り消せません';
        end if;
        update public.pf_admin_operations set remaining=0,revoked_at=now() where id=p_source;
        ledger_reason:='admin_test_revoke';
    elsif p_action='deduct_points' then
        if p_amount not between 1 and wallet.balance or p_item is not null then raise exception '減らすポイントを確認してください'; end if;
        credits:=-p_amount;
        ledger_reason:='admin_adjustment';
    elsif p_action='remove_item' then
        if p_amount<1 or p_item is null then raise exception 'アイテムと削除数を確認してください'; end if;
        perform public.pf_admin_remove_item(p_user,p_item,p_amount);
        perform public.pf_consume_test_grants(p_user,'grant_character',p_item,p_amount);
    elsif p_action='suspend' then
        if p_amount not between 1 and 720 then raise exception '停止期間は1〜720時間です'; end if;
        after_until:=now()+make_interval(hours=>p_amount);
        update public.pf_profiles set suspended=true,suspended_until=after_until where id=p_user;
    elsif p_action='unsuspend' then
        update public.pf_profiles set suspended=false,suspended_until=null where id=p_user;
    elsif p_action='reset_progress' then
        if p_confirm is distinct from p_user::text then raise exception '確認用の会員IDが一致しません'; end if;
        update public.pf_wallets set balance=0,earned_day=null,daily_earned=0,last_reward_at=null,checkin_day=null,streak=0 where user_id=p_user;
        delete from public.pf_ledger where user_id=p_user;
        delete from public.pf_inventory where user_id=p_user;
        delete from public.pf_mission_claims where user_id=p_user;
        -- Preserve shared event totals and past reward claims. Resetting one member
        -- must not remove other members' progress or allow another event reward.
        update public.pf_profiles set title='none',background='paper',equipped_title='none',equipped_outfit='paper',
            equipped_character='momo',favorite_character='momo',equipped_keyboard_theme='default' where id=p_user;
        update public.pf_admin_operations set remaining=0 where user_id=p_user and remaining>0;
    elsif p_action='delete_account' then
        if p_confirm is distinct from p_user::text then raise exception '確認用の会員IDが一致しません'; end if;
        delete from auth.users where id=p_user;
        return jsonb_build_object('deleted',true);
    else
        raise exception '操作が見つかりません';
    end if;

    insert into public.pf_admin_operations(id,actor,user_id,action,mode,item_id,amount,remaining,note)
    values(p_request,operator_id,p_user,p_action,p_mode,p_item,p_amount,
           case when p_mode='test' then p_amount else 0 end,note);
    if ledger_reason is not null then
        update public.pf_wallets set balance=balance+credits where user_id=p_user;
        insert into public.pf_ledger(user_id,request_id,reason,kind,item_id,amount,admin_actor,admin_note)
        values(p_user,p_request,ledger_reason,ledger_reason,p_item,credits,operator_id,note);
    end if;
    return jsonb_build_object('balance',case when p_action='reset_progress' then 0 else wallet.balance+credits end,'suspended_until',after_until);
end $$;

revoke all on function public.pf_is_suspended(boolean,timestamptz), public.pf_require_admin(),
    public.pf_admin_search(text),public.pf_admin_member(uuid),
    public.pf_consume_test_grants(uuid,text,text,integer),public.pf_track_test_spend(),
    public.pf_admin_remove_item(uuid,text,integer),
    public.pf_admin_manage(uuid,text,uuid,text,text,text,integer,uuid,text)
from public,anon,authenticated;
grant execute on function public.pf_admin_search(text),public.pf_admin_member(uuid),
    public.pf_admin_manage(uuid,text,uuid,text,text,text,integer,uuid,text)
to authenticated;

create or replace function public.pf_leaderboard() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=public.pf_require_user(); result jsonb; begin
 with scores as (
 select p.id,p.display_name,coalesce(sum(l.amount),0)::bigint as points
 from public.pf_profiles p left join public.pf_ledger l on l.user_id=p.id and l.reason='expression' and l.amount>0
 where p.leaderboard_opt_in and p.nickname_set and not public.pf_is_suspended(p.suspended,p.suspended_until) group by p.id,p.display_name
 ), ranked as (select *,dense_rank() over(order by points desc) as place from scores)
 select jsonb_build_object('entries',coalesce((select jsonb_agg(jsonb_build_object('place',x.place,'display_name',x.display_name,'points',x.points,'is_me',x.id=u) order by x.points desc,x.display_name,x.id)
 from (select * from ranked order by points desc,display_name,id limit 50) x),'[]'::jsonb),
 'me',(select jsonb_build_object('place',r.place,'display_name',r.display_name,'points',r.points,'is_me',true) from ranked r where r.id=u)) into result;
 return result;
end $$;


create or replace function public.pf_list_friend_rooms() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    u uuid := public.pf_require_user();
    today date := (now() at time zone 'Asia/Tokyo')::date;
begin
    return coalesce((
        select jsonb_agg(jsonb_build_object(
            'id', r.id, 'name', r.name, 'is_owner', r.owner_id = u,
            'invite_code', case when r.owner_id = u and r.invite_expires_at > now() then r.invite_code end,
            'members', (
                select coalesce(jsonb_agg(jsonb_build_object(
                    'name', p.display_name,
                    'points', case when w.earned_day = today then w.daily_earned else 0 end,
                    'is_me', m.user_id = u
                ) order by
                   case when w.earned_day = today then w.daily_earned else 0 end desc,
                   p.display_name, p.id), '[]'::jsonb)
                from public.pf_friend_members m
                join public.pf_profiles p on p.id = m.user_id
                join public.pf_wallets w on w.user_id = m.user_id
                where m.room_id = r.id and not public.pf_is_suspended(p.suspended,p.suspended_until)
            )
        ) order by r.name, r.id)
        from public.pf_friend_rooms r
        join public.pf_friend_members mine on mine.room_id = r.id and mine.user_id = u
    ), '[]'::jsonb);
end $$;


create or replace function public.pf_equip(p_slot text, p_item text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
  -- Serialize ownership validation with admin removal/reset.
  perform 1 from public.pf_profiles where id=u for update;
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

create or replace function public.pf_update_profile(p_name text,p_ranking boolean,p_background text,p_title text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare u uuid:=public.pf_require_user(); n text:=btrim(p_name); begin
 perform 1 from public.pf_profiles where id=u for update;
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

commit;
