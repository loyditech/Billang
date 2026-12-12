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

  IF paid_amount <> v_bill.total_amount THEN
    RAISE EXCEPTION 'Enter the full bill amount.';
  END IF;
  IF (SELECT coalesce(sum(confirmed_amount), 0) FROM public.bill_shares WHERE bill_id = target_bill) <> v_bill.total_amount THEN
    RAISE EXCEPTION 'Confirm all contributions before recording the landlord payment.';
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