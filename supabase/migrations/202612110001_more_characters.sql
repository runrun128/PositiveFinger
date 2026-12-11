-- PositiveFinger character expansion: the capsule can now draw the four new
-- companions as well as the original six.
begin;

create or replace function public.pf_action(p_action text,p_request uuid,p_item text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u uuid:=public.pf_require_user(); w public.pf_wallets; day_jst date:=(now() at time zone 'Asia/Tokyo')::date;
 delta integer:=0; cost integer; prize text; mission text; target integer; event public.pf_events; member public.pf_event_members; result jsonb;
begin
 select * into w from public.pf_wallets where user_id=u for update;
 if exists(select 1 from public.pf_ledger where user_id=u and request_id=p_request) then
   return jsonb_build_object('balance',w.balance,'duplicate',true,'item',(select reason from public.pf_ledger where user_id=u and request_id=p_request));
 end if;
 if w.earned_day is distinct from day_jst then w.daily_earned:=0; end if;
 if p_action='expression' then
   if w.daily_earned>=100 or (w.last_reward_at is not null and now()-w.last_reward_at<interval '30 seconds') then
     return jsonb_build_object('balance',w.balance,'awarded',false,'capped',w.daily_earned>=100);
   end if;
   delta:=5; w.daily_earned:=w.daily_earned+5; w.last_reward_at:=now();
   -- Update campaigns in a stable order to avoid deadlocks across different wallets.
   for event in select e.* from public.pf_events e join public.pf_event_members m on m.event_id=e.id and m.user_id=u
      where e.published and now() between e.starts_at and e.ends_at order by e.id for update of e loop
     update public.pf_events set progress=progress+1 where id=event.id;
     update public.pf_event_members set contribution=contribution+1 where event_id=event.id and user_id=u;
   end loop;
 elsif p_action='checkin' then
   if w.checkin_day=day_jst then return jsonb_build_object('balance',w.balance,'awarded',false); end if;
   w.streak:=case when w.checkin_day=day_jst-1 then w.streak+1 else 1 end;
   w.checkin_day:=day_jst; delta:=10;
 elsif p_action='mission' then
   if p_item='first_word' then target:=5; delta:=10;
   elsif p_item='five_words' then target:=25; delta:=20;
   else raise exception 'ミッションが見つかりません'; end if;
   if w.daily_earned<target then raise exception 'まだ達成していません'; end if;
   insert into public.pf_mission_claims values(u,day_jst,p_item) on conflict do nothing;
   if not found then return jsonb_build_object('balance',w.balance,'awarded',false); end if;
 elsif p_action='gacha' then
   cost:=25;
   prize:=(array['momo','soda','lemon','mint','lilac','peach','sora','hana','yuzu','mochi'])[floor(random()*10)::int+1];
   if w.balance<cost then raise exception 'ポイントが足りません'; end if;
   delta:=-cost;
   insert into public.pf_inventory values(u,prize,1) on conflict(user_id,item_id) do update set quantity=public.pf_inventory.quantity+1;
 elsif p_action='exchange' then
   cost:=case p_item when 'sky' then 100 when 'wordfriend' then 50 else null end;
   if cost is null then raise exception '交換アイテムが見つかりません'; end if;
   if w.balance<cost then raise exception 'ポイントが足りません'; end if;
   if exists(select 1 from public.pf_inventory where user_id=u and item_id=p_item) then raise exception '交換済みです'; end if;
   insert into public.pf_inventory values(u,p_item,1); delta:=-cost; prize:=p_item;
 elsif p_action='join_event' then
   select * into event from public.pf_events where id=p_item::uuid and published and now() between starts_at and ends_at for share;
   if not found then raise exception 'イベントは開催されていません'; end if;
   insert into public.pf_event_members(event_id,user_id) values(event.id,u) on conflict do nothing;
 elsif p_action='claim_event' then
   select * into event from public.pf_events where id=p_item::uuid and published for share;
   if not found or event.progress<event.goal then raise exception '目標達成前です'; end if;
   select * into member from public.pf_event_members where event_id=event.id and user_id=u for update;
   if not found or member.claimed or member.contribution<1 then raise exception '報酬を受け取れません'; end if;
   update public.pf_event_members set claimed=true where event_id=event.id and user_id=u; delta:=event.reward;
 else raise exception '無効な操作です'; end if;
 update public.pf_wallets set balance=w.balance+delta,earned_day=day_jst,daily_earned=w.daily_earned,
   last_reward_at=w.last_reward_at,streak=w.streak,checkin_day=w.checkin_day where user_id=u;
 insert into public.pf_ledger(user_id,request_id,reason,amount) values(u,p_request,coalesce(prize,p_action),delta);
 return jsonb_build_object('balance',w.balance+delta,'awarded',delta>0,'item',prize);
end $$;

revoke all on function public.pf_action(text, uuid, text) from public, anon;
grant execute on function public.pf_action(text, uuid, text) to authenticated;

commit;
