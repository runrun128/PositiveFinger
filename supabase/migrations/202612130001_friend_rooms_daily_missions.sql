begin;

create table public.pf_friend_rooms (
    id uuid primary key default gen_random_uuid(),
    owner_id uuid not null references public.pf_profiles(id) on delete cascade,
    name text not null check (char_length(name) between 1 and 24),
    invite_code uuid not null unique default gen_random_uuid(),
    invite_expires_at timestamptz not null default now() + interval '7 days'
);
create table public.pf_friend_members (
    room_id uuid not null references public.pf_friend_rooms(id) on delete cascade,
    user_id uuid not null references public.pf_profiles(id) on delete cascade,
    primary key (room_id, user_id)
);
create index pf_friend_members_user on public.pf_friend_members(user_id);
alter table public.pf_friend_rooms enable row level security;
alter table public.pf_friend_members enable row level security;
revoke all on public.pf_friend_rooms, public.pf_friend_members from public, anon, authenticated;

create function public.pf_list_friend_rooms() returns jsonb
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
                where m.room_id = r.id and not p.suspended
            )
        ) order by r.name, r.id)
        from public.pf_friend_rooms r
        join public.pf_friend_members mine on mine.room_id = r.id and mine.user_id = u
    ), '[]'::jsonb);
end $$;

create function public.pf_create_friend_room(p_name text, p_room uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
    u uuid := public.pf_require_user();
    name text := btrim(p_name);
begin
    if name is null or char_length(name) not between 1 and 24 or name ~ '[[:cntrl:]]' then
        raise exception 'ルーム名は1〜24文字で入力してください。';
    end if;
    insert into public.pf_friend_rooms(id, owner_id, name) values(p_room, u, name) on conflict(id) do nothing;
    if not exists(select 1 from public.pf_friend_rooms where id = p_room and owner_id = u) then
        raise exception 'ルームを作成できませんでした。';
    end if;
    insert into public.pf_friend_members(room_id, user_id) values(p_room, u) on conflict do nothing;
    return p_room;
end $$;

create function public.pf_join_friend_room(p_code uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
    u uuid := public.pf_require_user();
    selected_id uuid;
begin
    select id into selected_id from public.pf_friend_rooms
      where invite_code = p_code and invite_expires_at > now() for share;
    if not found then raise exception '招待が無効か期限切れです。ルームの作成者に新しい招待をお願いしてください。'; end if;
    insert into public.pf_friend_members(room_id, user_id) values(selected_id, u) on conflict do nothing;
    return selected_id;
end $$;

create function public.pf_rotate_friend_invite(p_room uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.pf_require_user();
begin
    update public.pf_friend_rooms set invite_code = gen_random_uuid(), invite_expires_at = now() + interval '7 days'
      where id = p_room and owner_id = u;
    if not found then raise exception '招待を更新できるのはルームの作成者だけです。'; end if;
end $$;

create function public.pf_leave_friend_room(p_room uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare u uuid := public.pf_require_user();
begin
    if exists(select 1 from public.pf_friend_rooms where id = p_room and owner_id = u) then
        raise exception '作成者は退出できません。';
    end if;
    delete from public.pf_friend_members where room_id = p_room and user_id = u;
end $$;

create function public.pf_daily_missions() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    u uuid := public.pf_require_user();
    today date := (now() at time zone 'Asia/Tokyo')::date;
    start_at timestamptz := today::timestamp at time zone 'Asia/Tokyo';
    end_at timestamptz := (today + 1)::timestamp at time zone 'Asia/Tokyo';
    words integer;
    hours integer;
    checked_in integer;
    claimed_count integer;
begin
    select count(*), count(distinct date_trunc('hour', created_at at time zone 'Asia/Tokyo'))
      into words, hours
      from public.pf_ledger
      where user_id = u and reason = 'expression' and amount > 0 and created_at >= start_at and created_at < end_at;
    select case when checkin_day = today then 1 else 0 end into checked_in from public.pf_wallets where user_id = u;
    select count(*) into claimed_count from public.pf_mission_claims where user_id = u and day = today;

    return jsonb_build_object('day', today, 'items', (
        select jsonb_agg(jsonb_build_object(
            'id', selected.id, 'title', selected.title, 'detail', selected.detail,
            'target', selected.target, 'reward', selected.reward, 'progress', selected.progress,
            'claimed', exists(select 1 from public.pf_mission_claims c
                where c.user_id = u and c.day = today and c.mission = selected.id),
            'limit_reached', claimed_count >= 2
        ) order by selected.group_no)
        from (
            select distinct on (v.group_no) v.*
            from (values
                (1, 'relay_two', 'ことばのバトン', '前向きな言葉でポイントを2回獲得しよう', 2, 10, words),
                (1, 'garden_three', 'ことばの花を咲かせよう', '前向きな言葉でポイントを3回獲得しよう', 3, 15, words),
                (1, 'stars_five', 'ことばの星あつめ', '前向きな言葉でポイントを5回獲得しよう', 5, 20, words),
                (2, 'visit', '相棒におはよう', 'きょうのチェックインを受け取ろう', 1, 5, checked_in),
                (2, 'two_hours', '時間差バトン', '別々の時間帯に1回ずつ、言葉でポイントを獲得しよう', 2, 15, hours),
                (2, 'one_and_visit', '挨拶から一歩', 'チェックインして、言葉でポイントを1回獲得しよう', 2, 10, checked_in + least(words, 1))
            ) as v(group_no, id, title, detail, target, reward, progress)
            order by v.group_no, md5(u::text || ':' || today::text || ':' || v.id)
        ) selected
    ));
end $$;

create function public.pf_claim_daily_mission(p_mission text, p_day date, p_request uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
    u uuid := public.pf_require_user();
    today date := (now() at time zone 'Asia/Tokyo')::date;
    balance_now integer;
    selection jsonb;
    reward integer;
begin
    select balance into balance_now from public.pf_wallets where user_id = u for update;
    if exists(select 1 from public.pf_ledger where user_id = u and request_id = p_request) then
        return jsonb_build_object('balance', balance_now, 'duplicate', true);
    end if;
    if p_day is distinct from today then raise exception '日付が変わりました。ミッションを読み込み直してください。'; end if;
    select value into selection from jsonb_array_elements(public.pf_daily_missions()->'items')
      where value->>'id' = p_mission;
    if not found then raise exception 'きょうのミッションが見つかりません。'; end if;
    if (selection->>'claimed')::boolean then return jsonb_build_object('balance', balance_now, 'duplicate', true); end if;
    if (selection->>'limit_reached')::boolean then raise exception 'きょうのミッションは受け取り済みです。'; end if;
    if (selection->>'progress')::integer < (selection->>'target')::integer then
        raise exception 'まだ達成していません。';
    end if;
    reward := (selection->>'reward')::integer;
    insert into public.pf_mission_claims(user_id, day, mission) values (u, today, p_mission);
    update public.pf_wallets set balance = balance + reward where user_id = u returning balance into balance_now;
    insert into public.pf_ledger(user_id, request_id, reason, amount, kind, item_id)
        values(u, p_request, 'mission', reward, 'mission', p_mission);
    return jsonb_build_object('balance', balance_now, 'duplicate', false);
end $$;

-- Older app builds still use pf_action('mission'). Keep both entry points
-- subject to the same two-claim limit; both hold the user's wallet row lock.
create function public.pf_limit_mission_claims() returns trigger
language plpgsql set search_path = '' as $$
begin
    if (select count(*) from public.pf_mission_claims where user_id = new.user_id and day = new.day) >= 2 then
        return null;
    end if;
    return new;
end $$;
create trigger pf_limit_mission_claims before insert on public.pf_mission_claims
    for each row execute function public.pf_limit_mission_claims();

revoke all on function public.pf_list_friend_rooms(), public.pf_create_friend_room(text, uuid),
    public.pf_join_friend_room(uuid), public.pf_rotate_friend_invite(uuid), public.pf_leave_friend_room(uuid),
    public.pf_daily_missions(), public.pf_claim_daily_mission(text, date, uuid), public.pf_limit_mission_claims()
    from public, anon, authenticated;
grant execute on function public.pf_list_friend_rooms(), public.pf_create_friend_room(text, uuid),
    public.pf_join_friend_room(uuid), public.pf_rotate_friend_invite(uuid), public.pf_leave_friend_room(uuid),
    public.pf_daily_missions(), public.pf_claim_daily_mission(text, date, uuid) to authenticated;

commit;
