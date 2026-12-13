begin;
alter table public.bill_payments add column if not exists rejection_reason text;
alter table public.bill_payments add column if not exists rejected_at timestamptz;
drop function public.reject_bill_payment(uuid);

-- RPC: Collector rejects a roommate's pending payment (preserved in bill_payments for audit trail)
create or replace function public.reject_bill_payment(target_payment uuid, reason text default null)
returns void
language plpgsql security definer set search_path = '' as $$
declare
  caller uuid := auth.uid();
  pay_rec public.bill_payments%rowtype;
  room_collector uuid;
begin
  if caller is null then
    raise exception 'Sign in first.';
  end if;

  select p.* into pay_rec
  from public.bill_payments p
  where p.id = target_payment
  for update;

  if not found or pay_rec.status <> 'pending' then
    raise exception 'Pending payment not found.';
  end if;

  select r.collector_id into room_collector
  from public.bills b
  join public.rooms r on r.id = b.room_id
  where b.id = pay_rec.bill_id;

  if room_collector <> caller then
    raise exception 'Only the collector can reject payments.';
  end if;

  update public.bill_payments
  set status = 'rejected', rejected_at = now(), rejection_reason = nullif(left(trim(reason), 200), '')
  where id = target_payment;
end;
$$;

revoke execute on function public.reject_bill_payment(uuid,text) from public, anon;
grant execute on function public.reject_bill_payment(uuid,text) to authenticated;
commit;
