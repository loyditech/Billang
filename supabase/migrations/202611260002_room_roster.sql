begin;
create or replace function public.join_billang_room(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  target_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  select id into target_id from public.rooms where invite_code = upper(trim(code)) for update;
  if target_id is null then raise exception 'That invite code is invalid.'; end if;
  if exists (select from public.room_members where room_id = target_id and user_id = caller) then return target_id; end if;
  if (select count(*) from public.room_members where room_id = target_id) >= 15 then
    raise exception 'This room is full (15 people).';
  end if;
  insert into public.room_members(room_id,user_id) values(target_id,caller);
  return target_id;
end;
$$;

create or replace function public.billang_roster(target_room uuid)
returns table(member_id uuid, display_name text)
language sql stable security definer set search_path = '' as $$
  select m.user_id, coalesce(nullif(trim(u.raw_user_meta_data->>'display_name'),''),'Roommate')
  from public.room_members m join auth.users u on u.id = m.user_id
  join public.rooms r on r.id = m.room_id
  where m.room_id = target_room and exists (
    select from public.room_members own where own.room_id = target_room and own.user_id = auth.uid())
  order by (m.user_id = r.collector_id) desc, 2, 1;
$$;
revoke all on function public.billang_roster(uuid) from public, anon;
grant execute on function public.billang_roster(uuid) to authenticated;
commit;
