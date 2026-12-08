begin;

alter table public.bills
  add column if not exists paid_to_landlord_at timestamptz,
  add column if not exists landlord_paid_amount numeric(12, 2),
  add column if not exists landlord_reference_number text,
  add column if not exists landlord_payment_method text default 'gcash',
  add column if not exists receipt_storage_path text;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'bill-receipts',
  'bill-receipts',
  false,
  10485760,
  array['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif']
)
on conflict (id) do update
set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create or replace function public.is_room_collector_for_object(object_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.rooms r
    where r.id::text = split_part(ltrim(object_name, '/'), '/', 1)
      and r.collector_id = auth.uid()
  );
$$;

create or replace function public.is_room_member_for_object(object_name text)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.room_members rm
    where rm.room_id::text = split_part(ltrim(object_name, '/'), '/', 1)
      and rm.user_id = auth.uid()
  );
$$;

revoke all on function public.is_room_collector_for_object(text), public.is_room_member_for_object(text) from public;
grant execute on function public.is_room_collector_for_object(text), public.is_room_member_for_object(text) to authenticated;

drop policy if exists "Room members can view bill receipts" on storage.objects;
create policy "Room members can view bill receipts"
on storage.objects for select to authenticated
using (
  bucket_id = 'bill-receipts'
  and public.is_room_member_for_object(name)
);

drop policy if exists "Room collector can upload bill receipts" on storage.objects;
create policy "Room collector can upload bill receipts"
on storage.objects for insert to authenticated
with check (
  bucket_id = 'bill-receipts'
  and public.is_room_collector_for_object(name)
);

drop policy if exists "Room collector can update bill receipts" on storage.objects;
create policy "Room collector can update bill receipts"
on storage.objects for update to authenticated
using (
  bucket_id = 'bill-receipts'
  and public.is_room_collector_for_object(name)
)
with check (
  bucket_id = 'bill-receipts'
  and public.is_room_collector_for_object(name)
);

drop policy if exists "Room collector can delete bill receipts" on storage.objects;
create policy "Room collector can delete bill receipts"
on storage.objects for delete to authenticated
using (
  bucket_id = 'bill-receipts'
  and public.is_room_collector_for_object(name)
);

commit;