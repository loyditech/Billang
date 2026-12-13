begin;

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 80),
  collector_id uuid not null references auth.users(id),
  invite_code text not null unique default ('BLG-' || upper(left(replace(gen_random_uuid()::text, '-', ''), 12))),
  unique (collector_id, name)
);

create table public.room_members (
  room_id uuid not null references public.rooms(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  primary key (room_id, user_id)
);
create index room_members_user_idx on public.room_members(user_id);

alter table public.rooms enable row level security;
alter table public.room_members enable row level security;
revoke all on public.rooms, public.room_members from anon, authenticated;
grant select on public.rooms, public.room_members to authenticated;

create policy read_own_memberships on public.room_members
  for select to authenticated using (user_id = (select auth.uid()));
create policy read_member_rooms on public.rooms
  for select to authenticated using (
    exists (select 1 from public.room_members m
      where m.room_id = rooms.id and m.user_id = (select auth.uid()))
  );

create function public.create_billang_room(room_name text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  new_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  if room_name is null or char_length(trim(room_name)) not between 1 and 80 then
    raise exception 'Enter a room name between 1 and 80 characters.';
  end if;
  insert into public.rooms (name, collector_id) values (trim(room_name), caller)
    on conflict (collector_id, name) do update set name = excluded.name
    returning id into new_id;
  insert into public.room_members (room_id, user_id) values (new_id, caller)
    on conflict do nothing;
  return new_id;
end;
$$;

create function public.join_billang_room(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  target_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  select id into target_id from public.rooms where invite_code = upper(trim(code));
  if target_id is null then raise exception 'That invite code is invalid.'; end if;
  insert into public.room_members (room_id, user_id) values (target_id, caller)
    on conflict do nothing;
  return target_id;
end;
$$;

revoke execute on function public.create_billang_room(text), public.join_billang_room(text) from public, anon, authenticated;
grant execute on function public.create_billang_room(text), public.join_billang_room(text) to authenticated;

commit;
