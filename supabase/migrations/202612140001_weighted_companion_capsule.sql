-- The previous pf_action capsule remains available to previously released clients.
begin;

create or replace function public.pf_capsule_odds()
returns table(item_id text, rarity text, odds_bps integer)
language sql stable set search_path='' as $$
    values
      ('momo', 'hidamari', 750),
      ('soda', 'hidamari', 750),
      ('lemon', 'hidamari', 750),
      ('mint', 'hidamari', 750),
      ('lilac', 'soyokaze', 400),
      ('peach', 'soyokaze', 400),
      ('sora', 'soyokaze', 400),
      ('hana', 'hoshishizuku', 300),
      ('yuzu', 'hoshishizuku', 300),
      ('mochi', 'hoshishizuku', 300),
      ('komugi', 'hidamari', 750),
      ('anko', 'hidamari', 750),
      ('shizuku', 'hidamari', 750),
      ('azuki', 'hidamari', 750),
      ('kohaku', 'soyokaze', 400),
      ('fuwa', 'soyokaze', 400),
      ('tsukimi', 'soyokaze', 400),
      ('hotaru', 'hoshishizuku', 300),
      ('hoshino', 'nijinokiseki', 200),
      ('niji', 'nijinokiseki', 200)
$$;

create or replace function public.pf_draw_companion(p_request uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare
    u uuid := public.pf_require_user();
    w public.pf_wallets;
    previous public.pf_ledger;
    prize text;
    ticket integer := floor(random() * 10000)::integer + 1;
begin
    if p_request is null then raise exception '抽選IDが必要です'; end if;
    select * into strict w from public.pf_wallets where user_id = u for update;

    select * into previous from public.pf_ledger where user_id = u and request_id = p_request;
    if found then
        if previous.kind <> 'gacha' then raise exception '抽選IDは使用済みです'; end if;
        return jsonb_build_object('balance', w.balance, 'item', previous.item_id, 'duplicate', true);
    end if;
    if w.balance < 25 then raise exception 'ポイントが足りません'; end if;

    select e.item_id into strict prize
    from (
        select item_id, sum(odds_bps) over (order by item_id collate "C") as upper_bound
        from public.pf_capsule_odds()
    ) e where e.upper_bound >= ticket
    order by e.upper_bound
    limit 1;

    insert into public.pf_inventory (user_id, item_id, quantity) values (u, prize, 1)
    on conflict (user_id, item_id) do update set quantity = public.pf_inventory.quantity + 1;
    update public.pf_wallets set balance = balance - 25 where user_id = u;
    insert into public.pf_ledger (user_id, request_id, reason, amount, kind, item_id)
    values (u, p_request, prize, -25, 'gacha', prize);
    return jsonb_build_object('balance', w.balance - 25, 'item', prize);
end $$;

revoke all on function public.pf_capsule_odds(), public.pf_draw_companion(uuid)
from public, anon;
grant execute on function public.pf_capsule_odds(), public.pf_draw_companion(uuid)
to authenticated;

commit;
