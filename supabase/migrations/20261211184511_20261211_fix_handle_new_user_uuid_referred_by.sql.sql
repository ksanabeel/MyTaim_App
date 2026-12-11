/*
# Make handle_new_user safe for UUID referred_by column

1. Purpose
- The `profiles.referred_by` column is of type UUID in this database.
  The previous version of the trigger stored the cleaned affiliate
  username text directly, which would fail at signup time with
  "invalid input syntax for type uuid" whenever a username (not a UUID)
  was sent.
2. Changes
- Recreate `handle_new_user()` (SECURITY DEFINER, search_path = public):
  - Normalizes username, phone, marketing_source as before
    (COALESCE over marketing_source / referral_source).
  - `referred_by`: if the sent value is a valid UUID it is kept as-is;
    otherwise it is treated as an affiliate username and resolved to
    that profile's UUID. If no matching profile exists yet, it is
    stored as NULL (signup still succeeds) instead of erroring.
  - INSERT ... ON CONFLICT (id) DO UPDATE with COALESCE preserved.
- Trigger `on_auth_user_created` recreated.
3. Security / Notes
- No schema changes. Idempotent.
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
  v_referred_raw text;
  v_referred_id uuid;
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

  v_referred_raw := NULLIF(btrim(regexp_replace(COALESCE(v_meta->>'referred_by', ''), '^@+', '')), '');
  IF v_referred_raw IS NOT NULL THEN
    IF v_referred_raw ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$' THEN
      v_referred_id := v_referred_raw::uuid;
    ELSE
      SELECT p.id INTO v_referred_id
      FROM public.profiles p
      WHERE lower(btrim(replace(p.username, ' ', ''))) = lower(btrim(replace(v_referred_raw, ' ', '')))
      LIMIT 1;
    END IF;
  END IF;

  INSERT INTO public.profiles (id, full_name, username, phone, marketing_source, referred_by)
  VALUES (NEW.id, v_full_name, v_username, v_phone, v_source, v_referred_id)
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
