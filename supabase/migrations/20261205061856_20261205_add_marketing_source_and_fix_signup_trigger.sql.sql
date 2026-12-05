/*
# Add marketing_source column and update signup trigger

## Problem
The "My Account" (ProfileSettings) page writes to a `marketing_source`
column, but the `profiles` table only had `referral_source`. New signups
also sent the join source as `referral_source` metadata, and the
referrer code ("referred_by") was not reliably transmitted.

## What This Migration Does
1. Adds a `marketing_source` text column to `public.profiles`.
2. Backfills it from `referral_source` so existing data is preserved.
   The old `referral_source` column is KEPT (never dropped).
3. Recreates `handle_new_user()` (SECURITY DEFINER, search_path pinned)
   to write the actual columns: full_name, username, phone,
   marketing_source, referred_by.
   - The join source is read as COALESCE(metadata 'marketing_source',
     metadata 'referral_source') so both old and new signups work.
   - referred_by accepts either a UUID or a referrer username (resolved
     to UUID by lookup, lowercased and de-@'d).
   - ON CONFLICT (id) DO UPDATE preserves existing values when the new
     value is NULL.
4. Grants UPDATE on the new column to authenticated (matching the
   existing column-scoped grant pattern) and SELECT access consistent
   with the table.

## Security
- No new policies; RLS state unchanged.
- Trigger remains SECURITY DEFINER with pinned search_path.

## Idempotency
Safe to re-run (IF NOT EXISTS, CREATE OR REPLACE, DROP TRIGGER IF EXISTS).
*/

ALTER TABLE profiles ADD COLUMN IF NOT EXISTS marketing_source text;

-- Backfill from the legacy column (no-op when already populated)
UPDATE profiles
SET marketing_source = referral_source
WHERE marketing_source IS NULL
  AND referral_source IS NOT NULL;

-- Column-scoped grant so the "My Account" page can save this field
GRANT SELECT, UPDATE (marketing_source) ON TABLE profiles TO authenticated;

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_meta          jsonb;
  v_username      text;
  v_source        text;
  v_ref_meta      text;
  v_referred_by   uuid;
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

  -- Join source: prefer the new key, fall back to the legacy key
  v_source := NULLIF(
    btrim(
      COALESCE(
        v_meta->>'marketing_source',
        v_meta->>'referral_source',
        ''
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
    marketing_source,
    referred_by
  )
  VALUES (
    new.id,
    NULLIF(btrim(COALESCE(v_meta->>'full_name', '')), ''),
    v_username,
    NULLIF(btrim(COALESCE(v_meta->>'phone', '')), ''),
    v_source,
    v_referred_by
  )
  ON CONFLICT (id) DO UPDATE SET
    full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
    username = COALESCE(EXCLUDED.username, profiles.username),
    phone = COALESCE(EXCLUDED.phone, profiles.phone),
    marketing_source = COALESCE(EXCLUDED.marketing_source, profiles.marketing_source),
    referred_by = COALESCE(EXCLUDED.referred_by, profiles.referred_by);

  RETURN new;
END;
$$;

-- Keep the trigger in place (idempotent)
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();
