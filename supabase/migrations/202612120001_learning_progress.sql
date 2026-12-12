create table public.pf_learning_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  course text not null check (course in ('lower', 'upper')),
  lesson_id text not null,
  score smallint not null check (score between 0 and 100),
  primary key (user_id, course, lesson_id),
  constraint pf_learning_lesson_id check (
    (course = 'lower' and lesson_id ~ '^u[0-9]{1,2}l[0-9]{1,2}$')
    or (course = 'upper' and lesson_id ~ '^c[0-9]{1,2}m[0-9]{1,2}$')
  )
);

alter table public.pf_learning_progress enable row level security;
revoke all on public.pf_learning_progress from public, anon, authenticated;
grant select, insert, delete on public.pf_learning_progress to authenticated;
grant update (score) on public.pf_learning_progress to authenticated;

create policy pf_learning_progress_owner on public.pf_learning_progress
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create function public.pf_save_learning_progress(p_user_id uuid, p_course text, p_results jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
begin
  if p_user_id is null or p_user_id is distinct from auth.uid() then
    raise exception 'Invalid learning account' using errcode = '42501';
  end if;
  if p_course is null or p_course not in ('lower', 'upper')
    or jsonb_typeof(p_results) is distinct from 'object' then
    raise exception 'Invalid learning results' using errcode = '22023';
  end if;
  if (select count(*) from jsonb_object_keys(p_results)) > 64
    or exists (
      select 1 from jsonb_each(p_results) as result(lesson_id, score)
      where jsonb_typeof(score) <> 'number' or score::text !~ '^[0-9]{1,3}$'
    ) then
    raise exception 'Invalid learning results' using errcode = '22023';
  end if;

  insert into public.pf_learning_progress as progress (user_id, course, lesson_id, score)
    select p_user_id, p_course, lesson_id, score::smallint
    from jsonb_each_text(p_results) as result(lesson_id, score)
  on conflict (user_id, course, lesson_id)
    do update set score = greatest(progress.score, excluded.score);
end;
$$;

revoke all on function public.pf_save_learning_progress(uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.pf_save_learning_progress(uuid, text, jsonb) to authenticated;
