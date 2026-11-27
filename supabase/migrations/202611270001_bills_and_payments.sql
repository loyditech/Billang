begin;

-- 1. Bills table
create table public.bills (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms(id) on delete cascade,
  category text not null check (category in ('electricity', 'wifi', 'water', 'other')),
  title text not null check (char_length(trim(title)) between 1 and 80),
  total_amount numeric(10, 2) not null check (total_amount > 0),
  due_date date not null,
  paid_to_landlord_at timestamptz,
  created_by uuid not null references auth.users(id),
  created_at timestamptz not null default now()
);
create index bills_room_idx on public.bills(room_id, due_date);

-- 2. Individual roommate shares per bill
create table public.bill_shares (
  bill_id uuid not null references public.bills(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  share_amount numeric(10, 2) not null check (share_amount >= 0),
  confirmed_amount numeric(10, 2) not null default 0 check (confirmed_amount >= 0),
  primary key (bill_id, user_id)
);
create index bill_shares_user_idx on public.bill_shares(user_id);

-- 3. Payment submissions (pending until collector confirms)
create table public.bill_payments (
  id uuid primary key default gen_random_uuid(),
  bill_id uuid not null references public.bills(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  amount numeric(10, 2) not null check (amount > 0),
  status text not null default 'pending' check (status in ('pending', 'confirmed', 'rejected')),
  created_at timestamptz not null default now(),
  confirmed_at timestamptz
);
create index bill_payments_bill_idx on public.bill_payments(bill_id, status);

-- Enable RLS & lock down direct writes (mutations go through validated RPCs)
alter table public.bills enable row level security;
alter table public.bill_shares enable row level security;
alter table public.bill_payments enable row level security;

revoke all on public.bills, public.bill_shares, public.bill_payments from anon, authenticated;
grant select on public.bills, public.bill_shares, public.bill_payments to authenticated;

create policy read_room_bills on public.bills
  for select to authenticated using (
    exists (select 1 from public.room_members m where m.room_id = bills.room_id and m.user_id = (select auth.uid()))
  );

create policy read_room_shares on public.bill_shares
  for select to authenticated using (
    exists (
      select 1 from public.bills b
      join public.room_members m on m.room_id = b.room_id
      where b.id = bill_shares.bill_id and m.user_id = (select auth.uid())
    )
  );

create policy read_room_payments on public.bill_payments
  for select to authenticated using (
    exists (
      select 1 from public.bills b
      join public.room_members m on m.room_id = b.room_id
      where b.id = bill_payments.bill_id and m.user_id = (select auth.uid())
    )
  );

-- 4. RPC: Collector creates a bill & splits equally among current room members
create or replace function public.create_billang_bill(
  target_room uuid,
  bill_category text,
  bill_title text,
  bill_total numeric,
  bill_due_date date
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  room_collector uuid;
  member_ids uuid[];
  member_count int;
  total_centavos bigint;
  base_centavos bigint;
  remainder_centavos bigint;
  new_bill_id uuid;
  i int;
  person_share numeric(10, 2);
begin
  if caller is null then raise exception 'Sign in first.'; end if;

  select collector_id into room_collector from public.rooms where id = target_room;
  if room_collector is null then raise exception 'Room not found.'; end if;
  if room_collector <> caller then
    raise exception 'Only the room collector can add a new bill.';
  end if;

  if bill_total is null or bill_total <= 0 then
    raise exception 'Enter a valid bill amount greater than 0.';
  end if;

  select array_agg(user_id order by (user_id = room_collector) desc, user_id)
    into member_ids
    from public.room_members
    where room_id = target_room;

  member_count := coalesce(array_length(member_ids, 1), 0);
  if member_count = 0 then raise exception 'No members in this room.'; end if;

  insert into public.bills (room_id, category, title, total_amount, due_date, created_by)
  values (target_room, bill_category, trim(bill_title), round(bill_total, 2), bill_due_date, caller)
  returning id into new_bill_id;

  -- Exact centavo splitting so shares always sum up to total_amount
  total_centavos := round(bill_total * 100);
  base_centavos := total_centavos / member_count;
  remainder_centavos := total_centavos % member_count;

  for i in 1 .. member_count loop
    person_share := (base_centavos + case when i <= remainder_centavos then 1 else 0 end) / 100.0;
    insert into public.bill_shares (bill_id, user_id, share_amount)
    values (new_bill_id, member_ids[i], person_share);
  end loop;

  return new_bill_id;
end;
$$;

-- 5. RPC: Roommate (or collector) records a payment
create or replace function public.record_bill_payment(
  target_bill uuid,
  pay_amount numeric
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  room_collector uuid;
  share_rec public.bill_shares%rowtype;
  pending_sum numeric(10, 2);
  remaining numeric(10, 2);
  is_collector boolean;
  new_payment_id uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;

  select r.collector_id into room_collector
  from public.bills b join public.rooms r on r.id = b.room_id
  where b.id = target_bill;

  if room_collector is null then raise exception 'Bill not found.'; end if;

  select * into share_rec from public.bill_shares
  where bill_id = target_bill and user_id = caller for update;

  if not found then raise exception 'You do not have a share on this bill.'; end if;

  select coalesce(sum(amount), 0) into pending_sum
  from public.bill_payments
  where bill_id = target_bill and user_id = caller and status = 'pending';

  remaining := share_rec.share_amount - share_rec.confirmed_amount - pending_sum;
  if pay_amount is null or pay_amount <= 0 or pay_amount > remaining then
    raise exception 'Enter an amount up to your remaining balance (₱%).', remaining;
  end if;

  is_collector := (caller = room_collector);

  insert into public.bill_payments (bill_id, user_id, amount, status, confirmed_at)
  values (
    target_bill,
    caller,
    round(pay_amount, 2),
    case when is_collector then 'confirmed' else 'pending' end,
    case when is_collector then now() else null end
  )
  returning id into new_payment_id;

  if is_collector then
    update public.bill_shares
    set confirmed_amount = confirmed_amount + round(pay_amount, 2)
    where bill_id = target_bill and user_id = caller;
  end if;

  return new_payment_id;
end;
$$;

-- 6. RPC: Collector confirms a roommate's pending payment
create or replace function public.confirm_bill_payment(target_payment uuid)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  pay_rec public.bill_payments%rowtype;
  room_collector uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;

  select p.* into pay_rec from public.bill_payments p where p.id = target_payment for update;
  if not found or pay_rec.status <> 'pending' then
    raise exception 'Pending payment not found.';
  end if;

  select r.collector_id into room_collector
  from public.bills b join public.rooms r on r.id = b.room_id
  where b.id = pay_rec.bill_id;

  if room_collector <> caller then
    raise exception 'Only the collector can confirm payments.';
  end if;

  update public.bill_payments
  set status = 'confirmed', confirmed_at = now()
  where id = target_payment;

  update public.bill_shares
  set confirmed_amount = confirmed_amount + pay_rec.amount
  where bill_id = pay_rec.bill_id and user_id = pay_rec.user_id;
end;
$$;

-- 7. RPC: Home screen aggregated payload for the logged-in user
create or replace function public.billang_home_summary(target_room uuid)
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

  with user_bills as (
    select
      b.id,
      b.category,
      b.title,
      b.total_amount,
      b.due_date,
      b.paid_to_landlord_at,
      coalesce(s.share_amount, 0) as share_amount,
      coalesce(s.confirmed_amount, 0) as confirmed_amount,
      coalesce((
        select sum(p.amount) from public.bill_payments p
        where p.bill_id = b.id and p.user_id = caller and p.status = 'pending'
      ), 0) as pending_amount,
      greatest(0, coalesce(s.share_amount, 0) - coalesce(s.confirmed_amount, 0)) as left_amount
    from public.bills b
    left join public.bill_shares s on s.bill_id = b.id and s.user_id = caller
    where b.room_id = target_room
    order by (b.paid_to_landlord_at is not null) asc, b.due_date asc, b.created_at desc
  )
  select jsonb_build_object(
    'total_owed', coalesce((select sum(left_amount) from user_bills where paid_to_landlord_at is null), 0),
    'total_pending', coalesce((select sum(pending_amount) from user_bills where paid_to_landlord_at is null), 0),
    'bills', coalesce((select jsonb_agg(to_jsonb(ub)) from user_bills ub), '[]'::jsonb)
  ) into result;

  return result;
end;
$$;

revoke execute on function
  public.create_billang_bill(uuid, text, text, numeric, date),
  public.record_bill_payment(uuid, numeric),
  public.confirm_bill_payment(uuid),
  public.billang_home_summary(uuid)
from public, anon;

grant execute on function
  public.create_billang_bill(uuid, text, text, numeric, date),
  public.record_bill_payment(uuid, numeric),
  public.confirm_bill_payment(uuid),
  public.billang_home_summary(uuid)
to authenticated;

commit;