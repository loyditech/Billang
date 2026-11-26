begin;

alter table public.rooms
  add column capacity integer not null default 15 check (capacity between 2 and 15);

create function public.create_billang_room(room_name text, room_capacity integer)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  new_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  if room_name is null or char_length(trim(room_name)) not between 1 and 80 then
    raise exception 'Enter a room name between 1 and 80 characters.';
  end if;
  if room_capacity is null or room_capacity not between 2 and 15 then
    raise exception 'Choose a capacity between 2 and 15.';
  end if;
  -- Repeated requests return the existing room without changing its capacity.
  insert into public.rooms(name, collector_id, capacity)
    values (trim(room_name), caller, room_capacity)
    on conflict (collector_id, name) do update set name = excluded.name
    returning id into new_id;
  insert into public.room_members(room_id, user_id)
    values (new_id, caller) on conflict do nothing;
  return new_id;
end;
$$;

create or replace function public.create_billang_room(room_name text)
returns uuid
language sql set search_path = '' as $$
  select public.create_billang_room(room_name, 15);
$$;

create or replace function public.join_billang_room(code text)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  target_id uuid;
  room_limit integer;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  -- Lock the room while counting and inserting so simultaneous joins respect capacity.
  select id, capacity into target_id, room_limit
    from public.rooms where invite_code = upper(trim(code)) for update;
  if target_id is null then raise exception 'That invite code is invalid.'; end if;
  if exists (select from public.room_members where room_id = target_id and user_id = caller) then
    return target_id;
  end if;
  if (select count(*) from public.room_members where room_id = target_id) >= room_limit then
    raise exception 'This room is full.';
  end if;
  insert into public.room_members(room_id,user_id) values(target_id,caller);
  return target_id;
end;
$$;

revoke all on function public.create_billang_room(text, integer) from public, anon;
grant execute on function public.create_billang_room(text, integer) to authenticated;

commit;
