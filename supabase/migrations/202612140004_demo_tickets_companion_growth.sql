-- Presentation-only tickets have a separate point balance and never deliver a benefit.
begin;

create table if not exists public.pf_demo_offers (
    id uuid primary key default gen_random_uuid(),
    title text not null check (char_length(title) between 1 and 80),
    kind text not null check (kind in ('discount','benefit','exchange')),
    partner text not null check (char_length(partner) between 1 and 80),
    description text not null check (char_length(description) <= 500),
    points integer not null check (points between 1 and 150),
    max_issues integer not null check (max_issues between 1 and 10000),
    issued_count integer not null default 0 check (issued_count between 0 and max_issues),
    valid_hours integer not null check (valid_hours between 1 and 720),
    published boolean not null default false,
    created_at timestamptz not null default now()
);

create table if not exists public.pf_demo_wallets (
    user_id uuid primary key references public.pf_profiles(id) on delete cascade,
    balance integer not null default 150 check (balance between 0 and 150)
);

create table if not exists public.pf_demo_tickets (
    id uuid primary key default gen_random_uuid(),
    user_id uuid not null references public.pf_profiles(id) on delete cascade,
    request_id uuid not null,
    offer_id uuid not null references public.pf_demo_offers(id),
    code text unique not null default ('PF-D-' || upper(replace(gen_random_uuid()::text,'-',''))),
    title text not null,
    kind text not null check (kind in ('discount','benefit','exchange')),
    partner text not null,
    points integer not null check (points > 0),
    issued_at timestamptz not null default now(),
    expires_at timestamptz not null,
    support_note text not null default '' check (char_length(support_note) <= 300),
    support_updated_at timestamptz,
    support_actor uuid references auth.users(id) on delete set null,
    unique(user_id, request_id),
    check (expires_at > issued_at)
);
create index if not exists pf_demo_tickets_owner on public.pf_demo_tickets(user_id, issued_at desc);

alter table public.pf_demo_offers enable row level security;
alter table public.pf_demo_wallets enable row level security;
alter table public.pf_demo_tickets enable row level security;
revoke all on public.pf_demo_offers, public.pf_demo_wallets, public.pf_demo_tickets from public, anon, authenticated;

create or replace function public.pf_demo_ticket_payload(ticket public.pf_demo_tickets)
returns jsonb language sql stable set search_path='' as $$
    select jsonb_build_object('id',ticket.id,'code',ticket.code,'title',ticket.title,'kind',ticket.kind,
        'partner',ticket.partner,'points',ticket.points,'issued_at',ticket.issued_at,
        'expires_at',ticket.expires_at,'expired',ticket.expires_at<=now())
$$;

create or replace function public.pf_demo_ticket_book() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
    return jsonb_build_object(
        'balance',coalesce((select balance from public.pf_demo_wallets where user_id=u),150),
        'offers',coalesce((select jsonb_agg(
            jsonb_build_object('id',id,'title',title,'kind',kind,'partner',partner,'description',description,
                'points',points,'remaining',max_issues-issued_count,'valid_hours',valid_hours)
            order by created_at desc,id)
            from public.pf_demo_offers where published),'[]'::jsonb),
        'tickets',coalesce((select jsonb_agg(public.pf_demo_ticket_payload(t) order by issued_at desc,id)
            from public.pf_demo_tickets t where user_id=u),'[]'::jsonb)
    );
end $$;

create or replace function public.pf_issue_demo_ticket(p_offer uuid,p_request uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
    u uuid:=public.pf_require_user();
    wallet public.pf_demo_wallets;
    offer public.pf_demo_offers;
    ticket public.pf_demo_tickets;
begin
    if p_offer is null or p_request is null then raise exception '交換品を確認してください'; end if;
    insert into public.pf_demo_wallets(user_id) values(u) on conflict do nothing;
    select * into strict wallet from public.pf_demo_wallets where user_id=u for update;
    select * into ticket from public.pf_demo_tickets where user_id=u and request_id=p_request;
    if found then
        if ticket.offer_id<>p_offer then raise exception '前回の交換品と一致しません'; end if;
        return public.pf_demo_ticket_payload(ticket);
    end if;
    select * into offer from public.pf_demo_offers where id=p_offer for update;
    if not found or not offer.published then raise exception 'チケットの発行は停止中です'; end if;
    if offer.issued_count>=offer.max_issues then raise exception '発行上限に達しました'; end if;
    if wallet.balance<offer.points then raise exception 'デモ用ポイントが足りません'; end if;
    update public.pf_demo_wallets set balance=balance-offer.points where user_id=u;
    update public.pf_demo_offers set issued_count=issued_count+1 where id=p_offer;
    insert into public.pf_demo_tickets(user_id,request_id,offer_id,title,kind,partner,points,expires_at)
    values(u,p_request,p_offer,offer.title,offer.kind,offer.partner,offer.points,now()+make_interval(hours=>offer.valid_hours))
    returning * into ticket;
    return public.pf_demo_ticket_payload(ticket);
end $$;

create or replace function public.pf_admin_demo_offers() returns jsonb
language plpgsql security definer set search_path='' as $$
begin
    perform public.pf_require_admin();
    return coalesce((select jsonb_agg(to_jsonb(o) order by created_at desc,id)
        from public.pf_demo_offers o),'[]'::jsonb);
end $$;

create or replace function public.pf_admin_save_demo_offer(
    p_id uuid,p_title text,p_kind text,p_partner text,p_description text,p_points integer,
    p_capacity integer,p_valid_hours integer,p_published boolean
) returns jsonb language plpgsql security definer set search_path='' as $$
declare
    offer public.pf_demo_offers;
    product_title text:=btrim(coalesce(p_title,''));
    partner_name text:=btrim(coalesce(p_partner,''));
    offer_description text:=btrim(coalesce(p_description,''));
begin
    perform public.pf_require_admin();
    if p_id is null or char_length(product_title) not between 1 and 80 or char_length(partner_name) not between 1 and 80
        or p_kind is null or p_kind not in ('discount','benefit','exchange')
        or char_length(offer_description)>500 or p_points is null or p_points not between 1 and 150
        or p_capacity is null or p_capacity not between 1 and 10000
        or p_valid_hours is null or p_valid_hours not between 1 and 720 or p_published is null then
        raise exception '交換品名・運営名・必要ポイント・発行上限・期限を確認してください';
    end if;
    insert into public.pf_demo_offers(id,title,kind,partner,description,points,max_issues,valid_hours,published)
    values(p_id,product_title,p_kind,partner_name,offer_description,p_points,p_capacity,p_valid_hours,p_published)
    on conflict(id) do nothing;
    select * into strict offer from public.pf_demo_offers where id=p_id for update;
    if p_capacity<offer.issued_count then raise exception '発行上限を発行済み枚数より小さくできません'; end if;
    update public.pf_demo_offers set title=product_title,kind=p_kind,partner=partner_name,description=offer_description,
        points=p_points,max_issues=p_capacity,valid_hours=p_valid_hours,published=p_published
    where id=p_id returning * into offer;
    return to_jsonb(offer);
end $$;

create or replace function public.pf_admin_demo_ticket(p_code text,p_note text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
    actor uuid:=public.pf_require_admin();
    lookup text:=upper(btrim(coalesce(p_code,'')));
    ticket public.pf_demo_tickets;
    member_name text;
begin
    if lookup !~ '^PF-D-[0-9A-F]{32}$' then raise exception 'チケットに表示されたコードを入力してください'; end if;
    if p_note is null then
        select * into ticket from public.pf_demo_tickets where code=lookup;
    else
        if char_length(btrim(p_note))>300 then raise exception '対応メモは300文字までです'; end if;
        update public.pf_demo_tickets set support_note=btrim(p_note),support_updated_at=now(),support_actor=actor
        where code=lookup returning * into ticket;
    end if;
    if not found then return null; end if;
    select display_name into member_name from public.pf_profiles where id=ticket.user_id;
    return public.pf_demo_ticket_payload(ticket) || jsonb_build_object(
        'member_name',member_name,'member_suffix',right(ticket.user_id::text,8),
        'support_note',ticket.support_note,'support_updated_at',ticket.support_updated_at);
end $$;

-- Growth is earned by the equipped companion when real expression points post.
-- The existing ledger reset removes growth and preserves the existing point rules.
alter table public.pf_ledger add column if not exists growth_companion text;
create index if not exists pf_ledger_companion_growth on public.pf_ledger(user_id,growth_companion)
where growth_companion is not null;

create or replace function public.pf_track_companion_growth() returns trigger
language plpgsql security definer set search_path='' as $$
begin
    select equipped_character into new.growth_companion from public.pf_profiles where id=new.user_id;
    return new;
end $$;
drop trigger if exists pf_track_companion_growth on public.pf_ledger;
create trigger pf_track_companion_growth before insert on public.pf_ledger
for each row when (new.reason='expression' and new.amount>0)
execute function public.pf_track_companion_growth();

revoke all on function public.pf_demo_ticket_payload(public.pf_demo_tickets),public.pf_track_companion_growth(),
    public.pf_demo_ticket_book(),public.pf_issue_demo_ticket(uuid,uuid),public.pf_admin_demo_offers(),
    public.pf_admin_save_demo_offer(uuid,text,text,text,text,integer,integer,integer,boolean),public.pf_admin_demo_ticket(text,text)
    from public, anon, authenticated;
grant execute on function public.pf_demo_ticket_book(),public.pf_issue_demo_ticket(uuid,uuid),
    public.pf_admin_demo_offers(),public.pf_admin_save_demo_offer(uuid,text,text,text,text,integer,integer,integer,boolean),
    public.pf_admin_demo_ticket(text,text) to authenticated;

create or replace function public.pf_bootstrap() returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid := public.pf_require_user();
begin
  return jsonb_build_object(
    'profile', (select to_jsonb(p) from public.pf_profiles p where id = u),
    'wallet', (select to_jsonb(w) from public.pf_wallets w where user_id = u),
    'inventory', coalesce((select jsonb_agg(i) from public.pf_inventory i where user_id = u), '[]'::jsonb),
    'companion_growth', coalesce((
      select jsonb_object_agg(growth_companion,uses) from (
        select growth_companion,count(*) as uses from public.pf_ledger
        where user_id=u and growth_companion is not null group by growth_companion
      ) counted
    ),'{}'::jsonb),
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

commit;
