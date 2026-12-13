begin;
create table public.bill_reminder_tokens (
  user_id uuid primary key references auth.users(id) on delete cascade,
  token uuid not null unique default gen_random_uuid()
);
alter table public.bill_reminder_tokens enable row level security;
revoke all on public.bill_reminder_tokens from public, authenticated, anon;

create function public.my_reminder_token() returns uuid
language plpgsql security definer set search_path = '' as $$
declare result uuid;
begin
  insert into public.bill_reminder_tokens(user_id) values(auth.uid())
    on conflict(user_id) do nothing;
  select token into strict result from public.bill_reminder_tokens where user_id = auth.uid();
  return result;
end;
$$;
revoke all on function public.my_reminder_token() from public, anon;
grant execute on function public.my_reminder_token() to authenticated;

create function public.bill_reminder_due(device_token uuid, target_bill uuid, expected_due date)
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.bill_reminder_tokens t
    join public.bill_shares s on s.user_id = t.user_id
    join public.bills b on b.id = s.bill_id
    where t.token = device_token and b.id = target_bill and b.due_date = expected_due
    and b.paid_to_landlord_at is null and exists (
      select 1 from public.room_members m where m.room_id=b.room_id and m.user_id=t.user_id
    ) and s.share_amount > s.confirmed_amount + coalesce((
      select sum(p.amount) from public.bill_payments p where p.bill_id=b.id
      and p.user_id=t.user_id and p.status='pending'
    ),0)
  );
$$;
revoke all on function public.bill_reminder_due(uuid,uuid,date) from public;
grant execute on function public.bill_reminder_due(uuid,uuid,date) to anon,authenticated;
commit;
