/*
# Resolve referred_by as affiliate username in signup trigger

1. Purpose
- The signup form now always sends `referred_by` as the affiliate's
  cleaned username (lowercase, no "@", no spaces), never a UUID.
2. Changes
- Recreate `handle_new_user()` (SECURITY DEFINER, search_path = public):
  - Reads signup metadata: full_name, username, phone.
  - Reads join source via COALESCE(raw_user_meta_data->>'marketing_source',
    raw_user_meta_data->>'referral_source') for backward compatibility.
  - `referred_by` is stored as the affiliate username as-is (after the same
    normalization). Any value that is not a valid UUID is treated as a
    username and stored verbatim; valid UUIDs are still accepted directly
    for robustness (older flows).
  - INSERT INTO profiles ... ON CONFLICT (id) DO UPDATE with
    COALESCE(EXCLUDED.x, profiles.x) so re-runs never null out data.
- Recreate trigger `on_auth_user_created` on auth.users AFTER INSERT.
3. Security
- Function stays SECURITY DEFINER with SET search_path = public so the
  profile row is written at signup time (pre-confirmation, no session),
  which intentionally bypasses RLS for this single controlled write.
4. Notes
- No columns are added or dropped; profiles schema is unchanged.
- Idempotent: safe to re-run.
*/

CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_username text;
  v_full_name text;
  v_phone text;
  v_source text;
  v_referred_by text;
  v_meta jsonb;
BEGIN
  v_meta := NEW.raw_user_meta_data;

  v_full_name := NULLIF(btrim(COALESCE(v_meta->>'full_name', '')), '');
  v_username := NULLIF(lower(btrim(regexp_replace(COALESCE(v_meta->>'username', ''), '^@+', ''))), '');
  v_phone := NULLIF(btrim(COALESCE(v_meta->>'phone', '')), '');

  v_source := NULLIF(btrim(COALESCE(
    v_meta->>'marketing_source',
    v_meta->>'referral_source'
  )), '');

  v_referred_by := NULLIF(btrim(regexp_replace(COALESCE(v_meta->>'referred_by', ''), '^@+', '')), '');
  IF v_referred_by IS NOT NULL THEN
    IF v_referred_by ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
      -- Already a UUID: keep as-is (legacy flows).
      v_referred_by := lower(v_referred_by);
    ELSE
      -- Normalize as a username: lowercase, strip spaces.
      v_referred_by := lower(btrim(replace(v_referred_by, ' ', '')));
    END IF;
  END IF;

  INSERT INTO public.profiles (id, full_name, username, phone, marketing_source, referred_by)
  VALUES (NEW.id, v_full_name, v_username, v_phone, v_source, v_referred_by)
  ON CONFLICT (id) DO UPDATE SET
    full_name = COALESCE(EXCLUDED.full_name, profiles.full_name),
    username = COALESCE(EXCLUDED.username, profiles.username),
    phone = COALESCE(EXCLUDED.phone, profiles.phone),
    marketing_source = COALESCE(EXCLUDED.marketing_source, profiles.marketing_source),
    referred_by = COALESCE(EXCLUDED.referred_by, profiles.referred_by);

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;

CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.handle_new_user();
