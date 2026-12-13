ALTER TABLE public.bills
  ADD COLUMN IF NOT EXISTS paid_to_landlord_at timestamptz,
  ADD COLUMN IF NOT EXISTS landlord_paid_amount numeric(12, 2),
  ADD COLUMN IF NOT EXISTS landlord_reference_number text,
  ADD COLUMN IF NOT EXISTS landlord_payment_method text DEFAULT 'gcash',
  ADD COLUMN IF NOT EXISTS receipt_storage_path text;

-- create private storage bucket for landlord receipts
INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'bill-receipts',
  'bill-receipts',
  false,
  10485760, -- 10 MB
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/heic', 'image/heif']
)
ON CONFLICT (id) DO UPDATE
SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;

-- storage RLS Policies for bucket 'bill-receipts'
-- Path convention: {room_id}/{bill_id}/{filename}

DROP POLICY IF EXISTS "Room members can view bill receipts" ON storage.objects;
CREATE POLICY "Room members can view bill receipts"
ON storage.objects
FOR SELECT
TO authenticated
USING (
  bucket_id = 'bill-receipts'
  AND EXISTS (
    SELECT 1
    FROM public.room_members rm
    WHERE rm.room_id::text = (storage.foldername(name))[1]
      AND rm.user_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "Room collector can upload bill receipts" ON storage.objects;
CREATE POLICY "Room collector can upload bill receipts"
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'bill-receipts'
  AND EXISTS (
    SELECT 1
    FROM public.rooms r
    WHERE r.id::text = (storage.foldername(name))[1]
      AND r.collector_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "Room collector can update bill receipts" ON storage.objects;
CREATE POLICY "Room collector can update bill receipts"
ON storage.objects
FOR UPDATE
TO authenticated
USING (
  bucket_id = 'bill-receipts'
  AND EXISTS (
    SELECT 1
    FROM public.rooms r
    WHERE r.id::text = (storage.foldername(name))[1]
      AND r.collector_id = auth.uid()
  )
);

DROP POLICY IF EXISTS "Room collector can delete bill receipts" ON storage.objects;
CREATE POLICY "Room collector can delete bill receipts"
ON storage.objects
FOR DELETE
TO authenticated
USING (
  bucket_id = 'bill-receipts'
  AND EXISTS (
    SELECT 1
    FROM public.rooms r
    WHERE r.id::text = (storage.foldername(name))[1]
      AND r.collector_id = auth.uid()
  )
);

-- RPC: Mark a bill as paid to the landlord (collector only)
CREATE OR REPLACE FUNCTION public.mark_bill_paid_to_landlord(
  target_bill uuid,
  paid_amount numeric,
  paid_at timestamptz DEFAULT now(),
  reference_number text DEFAULT NULL,
  payment_method text DEFAULT 'gcash',
  receipt_path text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_bill public.bills%ROWTYPE;
  v_collector_id uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Authentication required.';
  END IF;

  SELECT *
  INTO v_bill
  FROM public.bills
  WHERE id = target_bill
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Bill not found.';
  END IF;

  SELECT collector_id
  INTO v_collector_id
  FROM public.rooms
  WHERE id = v_bill.room_id;

  IF v_collector_id IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Only the room collector can mark this bill as paid to the landlord.';
  END IF;

  IF v_bill.paid_to_landlord_at IS NOT NULL THEN
    RAISE EXCEPTION 'This bill has already been marked as paid to the landlord.';
  END IF;

  IF paid_amount IS NULL OR paid_amount <= 0 THEN
    RAISE EXCEPTION 'Enter a valid payment amount greater than zero.';
  END IF;

  IF receipt_path IS NULL OR btrim(receipt_path) = '' THEN
    RAISE EXCEPTION 'Please attach a receipt before marking this bill as paid.';
  END IF;

  UPDATE public.bills
  SET
    paid_to_landlord_at = COALESCE(paid_at, now()),
    landlord_paid_amount = paid_amount,
    landlord_reference_number = NULLIF(btrim(reference_number), ''),
    landlord_payment_method = COALESCE(NULLIF(btrim(payment_method), ''), 'gcash'),
    receipt_storage_path = btrim(receipt_path)
  WHERE id = target_bill;
END;
$$;

REVOKE ALL ON FUNCTION public.mark_bill_paid_to_landlord(uuid, numeric, timestamptz, text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.mark_bill_paid_to_landlord(uuid, numeric, timestamptz, text, text, text) TO authenticated;