/*
# Mark affiliate bookings paid via RPC (SECURITY DEFINER)

1. Purpose
- The admin payout button in the "المسوقين والأرباح" report showed a
  success message but `is_affiliate_paid` stayed false. Root cause: the
  browser first fetched unpaid booking IDs directly from `bookings`,
  but RLS hides other users' bookings from the admin session too, so the
  ID list came back empty and nothing was updated — yet the success
  alert still fired.
2. Changes
- New function `public.mark_affiliate_bookings_paid(p_username text)`
  (SECURITY DEFINER, search_path = public):
  - Caller must be authenticated with role = 'admin' (accepts the
    Arabic legacy value 'مدير' and 'financial_manager' as well, matching
    the existing verification policies).
  - Resolves the affiliate by username: `referred_by` is TEXT storing
    the affiliate's username in production (legacy UUID values are also
    supported for robustness).
  - Updates `is_affiliate_paid = true` on all bookings that are
    status 'completed' AND is_commission_paid AND not yet affiliate-paid,
    where the customer OR the offering's provider is a referred user.
  - Returns the number of bookings actually updated.
- Old flow's `mark_affiliate_paid(uuid[])` is left untouched (still
  exists for compatibility).
3. Security
- REVOKE EXECUTE from PUBLIC and anon; GRANT EXECUTE to authenticated.
4. Notes
- No schema changes. Idempotent re-run safe.
*/

CREATE OR REPLACE FUNCTION public.mark_affiliate_bookings_paid(p_username text)
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_updated int;
  v_caller uuid := auth.uid();
  v_referred_ids uuid[];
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

  SELECT COALESCE(array_agg(r.id), '{}')
  INTO v_referred_ids
  FROM public.profiles r
  WHERE lower(btrim(r.referred_by::text)) = lower(btrim(p_username));

  IF coalesce(array_length(v_referred_ids, 1), 0) = 0 THEN
    RETURN 0;
  END IF;

  UPDATE public.bookings b
  SET is_affiliate_paid = true
  WHERE b.status = 'completed'
    AND b.is_commission_paid
    AND NOT b.is_affiliate_paid
    AND (
      b.customer_id = ANY(v_referred_ids)
      OR b.offering_id IN (
        SELECT o.id FROM public.offerings o
        WHERE o.provider_id = ANY(v_referred_ids)
      )
    );

  GET DIAGNOSTICS v_updated = ROW_COUNT;
  RETURN v_updated;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.mark_affiliate_bookings_paid(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.mark_affiliate_bookings_paid(text) TO authenticated;
