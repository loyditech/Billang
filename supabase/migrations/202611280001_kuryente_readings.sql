begin;

-- 1. Kuryente meter readings table
create table public.kuryente_readings (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  start_date date not null,
  end_date date not null check (end_date >= start_date),
  start_kwh integer not null check (start_kwh >= 0),
  end_kwh integer not null check (end_kwh >= 0),
  kwh_used integer not null check (kwh_used >= 0),
  rate_per_kwh numeric(10, 2) not null check (rate_per_kwh > 0),
  rate_source text not null default '',
  meter_reset boolean not null default false,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
create index kuryente_readings_room_idx on public.kuryente_readings(room_id, end_date, created_at);

-- Enable RLS & lock down direct writes (mutations go through validated RPCs)
alter table public.kuryente_readings enable row level security;
revoke all on public.kuryente_readings from anon, authenticated;
grant select on public.kuryente_readings to authenticated;

create policy read_room_kuryente on public.kuryente_readings
  for select to authenticated using (
    exists (
      select 1 from public.room_members m
      where m.room_id = kuryente_readings.room_id and m.user_id = (select auth.uid())
    )
  );

-- 2. RPC: Save a kuryente meter reading for the room
create or replace function public.save_kuryente_reading(
  target_room uuid,
  p_start_date date,
  p_end_date date,
  p_start_kwh integer,
  p_end_kwh integer,
  p_kwh_used integer,
  p_rate_per_kwh numeric,
  p_rate_source text,
  p_meter_reset boolean default false
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  new_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  if not exists (
    select 1 from public.room_members where room_id = target_room and user_id = caller
  ) then
    raise exception 'Access denied.';
  end if;

  if p_end_date < p_start_date then
    raise exception 'End date cannot be earlier than start date.';
  end if;
  if p_start_kwh < 0 or p_end_kwh < 0 or p_kwh_used < 0 then
    raise exception 'Meter readings must be 0 or higher.';
  end if;
  if p_end_kwh < p_start_kwh and not coalesce(p_meter_reset, false) then
    raise exception 'End reading is lower than start reading. Tick "Meter was reset" if it rolled over.';
  end if;
  if p_rate_per_kwh is null or p_rate_per_kwh <= 0 then
    raise exception 'Enter a valid rate per kWh greater than 0.';
  end if;

  insert into public.kuryente_readings (
    room_id,
    start_date,
    end_date,
    start_kwh,
    end_kwh,
    kwh_used,
    rate_per_kwh,
    rate_source,
    meter_reset,
    created_by
  )
  values (
    target_room,
    p_start_date,
    p_end_date,
    p_start_kwh,
    p_end_kwh,
    p_kwh_used,
    round(p_rate_per_kwh, 2),
    trim(coalesce(p_rate_source, '')),
    coalesce(p_meter_reset, false),
    caller
  )
  returning id into new_id;

  return new_id;
end;
$$;

-- 3. RPC: Fetch room kuryente history, active member count, and latest electricity bill
create or replace function public.billang_kuryente_summary(target_room uuid)
returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  result jsonb;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  if not exists (
    select 1 from public.room_members where room_id = target_room and user_id = caller
  ) then
    raise exception 'Access denied.';
  end if;

  select jsonb_build_object(
    'member_count', coalesce((
      select count(*)::int from public.room_members where room_id = target_room
    ), 1),
    'latest_electricity_bill_title', (
      select b.title
      from public.bills b
      where b.room_id = target_room and b.category = 'electricity'
      order by b.due_date desc, b.created_at desc
      limit 1
    ),
    'readings', coalesce((
      select jsonb_agg(to_jsonb(r) order by r.end_date asc, r.created_at asc)
      from public.kuryente_readings r
      where r.room_id = target_room
    ), '[]'::jsonb)
  ) into result;

  return result;
end;
$$;

revoke execute on function
  public.save_kuryente_reading(uuid, date, date, integer, integer, integer, numeric, text, boolean),
  public.billang_kuryente_summary(uuid)
from public, anon;

grant execute on function
  public.save_kuryente_reading(uuid, date, date, integer, integer, integer, numeric, text, boolean),
  public.billang_kuryente_summary(uuid)
to authenticated;

commit;