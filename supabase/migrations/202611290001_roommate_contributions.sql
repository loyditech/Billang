begin;

-- Room members can read the existing payment totals. Keep references private.
create table public.bill_payment_details (
  payment_id uuid primary key references public.bill_payments(id) on delete cascade,
  method text not null check (method in ('cash', 'gcash', 'maya', 'bank')),
  reference_number text check (char_length(reference_number) <= 80)
);

alter table public.bill_payment_details enable row level security;
revoke all on public.bill_payment_details from anon, authenticated;
grant select on public.bill_payment_details to authenticated;

create policy read_own_or_collected_payment_details on public.bill_payment_details
  for select to authenticated using (
    exists (
      select 1
      from public.bill_payments p
      join public.bills b on b.id = p.bill_id
      join public.rooms r on r.id = b.room_id
      where p.id = payment_id and (p.user_id = (select auth.uid()) or r.collector_id = (select auth.uid()))
    )
  );

create function public.record_bill_contribution(
  target_bill uuid,
  pay_amount numeric,
  pay_method text,
  pay_reference text
) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  payment uuid;
begin
  if caller is null then raise exception 'Sign in first.'; end if;
  if not exists (
    select 1 from public.bills b
    join public.room_members m on m.room_id = b.room_id and m.user_id = caller
    join public.rooms r on r.id = b.room_id
    where b.id = target_bill and b.paid_to_landlord_at is null and r.collector_id <> caller
  ) then raise exception 'This bill is not open for roommate contributions.'; end if;

  if pay_amount is null or pay_amount <= 0 or pay_amount <> round(pay_amount, 2) then
    raise exception 'Enter a positive amount with up to two decimal places.';
  end if;
  if pay_method is null or pay_method not in ('cash', 'gcash', 'maya', 'bank') then
    raise exception 'Choose a payment method.';
  end if;
  if char_length(trim(pay_reference)) > 80 then
    raise exception 'Reference number is too long.';
  end if;

  payment := public.record_bill_payment(target_bill, pay_amount);
  insert into public.bill_payment_details(payment_id, method, reference_number)
    values (payment, pay_method, nullif(trim(pay_reference), ''));
  return payment;
end;
$$;

revoke all on function public.record_bill_contribution(uuid, numeric, text, text) from public, anon;
grant execute on function public.record_bill_contribution(uuid, numeric, text, text) to authenticated;

commit;
