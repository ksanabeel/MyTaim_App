/*
# Fix signup profile data not persisting (refresh handle_new_user trigger)

## Problem
New users fill in full name, username, phone, referral source, and referrer
code at signup, but these values were not reliably written to
`public.profiles` when the row was created by the auth trigger. Users then
had to re-enter their data from the "My Account" page.

## What This Migration Does
1. Recreates the `handle_new_user()` trigger function (SECURITY DEFINER,
   pinned `search_path = public`) so it reads the signup fields directly
   from `NEW.raw_user_meta_data` (which the frontend populates via
   `supabase.auth.signUp({ options: { data: {...} } })`).
2. Username is normalized on write: trimmed, leading `@` stripped, and
   lowercased — matching the frontend's cleanup.
3. The referrer code stored in `raw_user_meta_data.referred_by` may be a
   username string or a UUID; the function resolves a username against
   `profiles.username` to get the referrer's UUID. A raw UUID value is
   used directly.
4. Uses `ON CONFLICT (id) DO UPDATE` so re-firing is safe and never
   conflicts — existing non-null profile values are preserved unless the
   metadata provides a replacement.
5. Ensures the `on_auth_user_created` trigger exists on `auth.users`.

## Columns Written (must match the "My Account" page fields)
- `full_name`        ← metadata `full_name`
- `username`         ← metadata `username` (trimmed, de-@'d, lowercased)
- `phone`            ← metadata `phone`
- `referral_source`  ← metadata `referral_source` ("how did you hear about us")
- `referred_by`      ← metadata `referred_by` (referrer username or UUID)

## Security
- Function stays SECURITY DEFINER so it can insert into `public.profiles`
  at auth time, before the user has a session (RLS does not block it
  because the trigger runs as the function owner, which bypasses RLS).
- `search_path` is pinned to `public` to prevent schema-shadowing attacks.
- No grants changed; the trigger fires server-side and is not exposed to
  client roles.
- If the referrer lookup fails or the metadata value is empty, the insert
  proceeds with `referred_by = NULL` rather than failing the signup.

## Idempotency
Safe to re-run: `CREATE OR REPLACE FUNCTION` and `DROP TRIGGER IF EXISTS`
are both idempotent.
*/

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_meta        jsonb;
  v_username    text;
  v_ref_meta    text;
  v_referred_by uuid;
BEGIN
  v_meta := new.raw_user_meta_data;

  -- Normalize username: trim, strip leading @, lowercase
  v_username := NULLIF(
    lower(
      btrim(
        regexp_replace(
          COALESCE(v_meta->>'username', ''),
          '^@+', ''
        )
      )
    ),
    ''
  );

  -- Resolve referrer: metadata may contain a UUID or a referrer username
  v_ref_meta := NULLIF(btrim(COALESCE(v_meta->>'referred_by', '')), '');

  IF v_ref_meta IS NOT NULL THEN
    IF v_ref_meta ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
      v_referred_by := v_ref_meta::uuid;
    ELSE
      SELECT p.id INTO v_referred_by
      FROM profiles p
      WHERE p.username = lower(btrim(regexp_replace(v_ref_meta, '^@+', '')))
      LIMIT 1;
    END IF;
  END IF;

  INSERT INTO profiles (
    id,
    full_name,
    username,
    phone,
    referral_source,
    referred_by
  )
  VALUES (
    new.id,
    NULLIF(btrim(COALESCE(v_meta->>'full_name', '')), ''),
    v_username,
    NULLIF(btrim(COALESCE(v_meta->>'phone', '')), ''),
    NULLIF(btrim(COALESCE(v_meta->>'referral_source', '')), ''),
    v_referred_by
  )
  ON CONFLICT (id) DO UPDATE SET
    full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
    username = COALESCE(EXCLUDED.username, profiles.username),
    phone = COALESCE(EXCLUDED.phone, profiles.phone),
    referral_source = COALESCE(EXCLUDED.referral_source, profiles.referral_source),
    referred_by = COALESCE(EXCLUDED.referred_by, profiles.referred_by);

  RETURN new;
END;
$$;

-- Keep the trigger in place (idempotent)
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();
