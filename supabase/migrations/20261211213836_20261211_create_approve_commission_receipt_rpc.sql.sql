/*
# Approve commission receipt via RPC (SECURITY DEFINER)

1. Purpose
- The admin "اعتماد وإخفاء المطالبة" button in the inbound messages tab
  showed a success message but never flipped `is_commission_paid` on the
  provider's bookings. Root cause: the browser first fetched unpaid
  booking IDs directly from `bookings`, but RLS hides other users'
  bookings from the admin session too, so the ID list came back empty
  and nothing was updated — yet the success alert still fired.
2. Changes
- New function `public.approve_commission_receipt(p_message_id uuid, p_provider_id uuid)`
  (SECURITY DEFINER, search_path = public):
  - Caller must be authenticated with role = 'admin' (accepts the
    Arabic legacy value 'مدير' and 'financial_manager' as well, matching
    the existing verification functions).
  - Marks the receipt message as read (is_read = true) so the claim is
    hidden from the admin panel.
  - Updates `is_commission_paid = true` on every completed, not-yet-
    commission-paid booking whose offering belongs to the provider.
  - Returns the number of bookings actually zeroed out.
- The old browser-side flow (fetch IDs under RLS + mark_commission_paid)
  is replaced in the app by a single call to this function.
3. Security
- REVOKE EXECUTE from PUBLIC and anon; GRANT EXECUTE to authenticated.
- No new tables or columns. Idempotent re-run safe.
*/

CREATE OR REPLACE FUNCTION public.approve_commission_receipt(
  p_message_id uuid,
  p_provider_id uuid
)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_updated int;
  v_caller uuid := auth.uid();
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = v_caller
      AND role IN ('admin', 'مدير', 'financial_manager')
  ) THEN
    RAISE EXCEPTION 'Not authorized';
  END IF;

  IF p_provider_id IS NULL THEN
    RAISE EXCEPTION 'Provider is required';
  END IF;

  -- 1. صفر مديونية المزود: تحديد كل الحجوزات المكتملة غير المسددة عمولتها لخدمات هذا المزود
  UPDATE public.bookings b
  SET is_commission_paid = true
  WHERE b.status = 'completed'
    AND NOT b.is_commission_paid
    AND b.offering_id IN (
      SELECT o.id FROM public.offerings o
      WHERE o.provider_id = p_provider_id
    );

  GET DIAGNOSTICS v_updated = ROW_COUNT;

  -- 2. اعتماد الإيصال: إخفاء المطالبة من لوحة الإدارة
  IF p_message_id IS NOT NULL THEN
    UPDATE public.contact_messages
    SET is_read = true
    WHERE id = p_message_id;
  END IF;

  RETURN v_updated;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.approve_commission_receipt(uuid, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.approve_commission_receipt(uuid, uuid) TO authenticated;
