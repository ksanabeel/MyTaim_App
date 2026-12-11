/*
# Affiliate earnings RPC (SECURITY DEFINER)

1. Purpose
- The affiliate dashboard card ("أرباح التسويق بالعمولة") showed 0.00 SAR
  because the browser reads bookings through RLS, which only lets a user
  see bookings where they are the customer or the provider. Bookings made
  by the affiliate's referred users are invisible to the affiliate's
  client, so browser-side totals were always 0. The admin report showed
  correct numbers because it runs with broader visibility.
2. Changes
- New function `public.get_affiliate_earnings()` (SECURITY DEFINER,
  search_path = public):
  - Caller identified via auth.uid(); referred users are profiles whose
    referred_by = caller's username.
  - Counts bookings with status 'completed' AND is_commission_paid where
    the customer OR the offering's provider is a referred user.
  - Replicates app financials: manual bookings earn no commission;
    otherwise commission = (proposed_price if > 0 else offering price x
    quantity) x platform_settings.commission_rate (default 0.1);
    affiliate earnings = commission x affiliate_rate (default 0.2).
  - Returns total_earnings, unpaid_earnings (is_affiliate_paid = false),
    referred_clients.
- RLS bypass is intentional and safe: aggregates only bookings tied to
  the caller's own referrals.
3. Security
- REVOKE EXECUTE from PUBLIC and anon; GRANT EXECUTE to authenticated.
4. Notes
- No schema changes. Idempotent.
*/

CREATE OR REPLACE FUNCTION public.get_affiliate_earnings()
RETURNS TABLE (total_earnings numeric, unpaid_earnings numeric, referred_clients bigint)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  WITH me AS (
    SELECT username FROM public.profiles WHERE id = auth.uid()
  ),
  rates AS (
    SELECT
      COALESCE((SELECT commission_rate FROM public.platform_settings WHERE id = 1), 0.1) AS comm_rate,
      COALESCE((SELECT affiliate_rate FROM public.platform_settings WHERE id = 1), 0.2) AS aff_rate
  ),
  referred AS (
    SELECT p.id
    FROM public.profiles p, me
    WHERE me.username IS NOT NULL AND p.referred_by IS NOT NULL
      AND p.referred_by = (SELECT p2.id FROM public.profiles p2 WHERE p2.id = p.referred_by AND p2.username = me.username)
  ),
  booking_fin AS (
    SELECT
      b.is_affiliate_paid,
      CASE
        WHEN b.is_manual_booking THEN 0
        ELSE
          (CASE
            WHEN COALESCE(b.proposed_price, 0) > 0 THEN b.proposed_price
            ELSE COALESCE(o.price, 0) * COALESCE(b.quantity, 1)
          END) * r.comm_rate
      END AS platform_commission
    FROM public.bookings b
    JOIN public.offerings o ON o.id = b.offering_id
    CROSS JOIN rates r
    WHERE b.status = 'completed'
      AND b.is_commission_paid
      AND (
        b.customer_id IN (SELECT id FROM referred)
        OR o.provider_id IN (SELECT id FROM referred)
      )
  )
  SELECT
    COALESCE(SUM(platform_commission), 0) * (SELECT aff_rate FROM rates),
    COALESCE(SUM(CASE WHEN NOT is_affiliate_paid THEN platform_commission ELSE 0 END), 0) * (SELECT aff_rate FROM rates),
    (SELECT COUNT(*) FROM referred)
  FROM booking_fin;
$$;

REVOKE EXECUTE ON FUNCTION public.get_affiliate_earnings() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_affiliate_earnings() TO authenticated;
